/// 阅读页的听书条：番茄服务端合成的朗读音频，按时间轴跟读，读完自动接下一章。
///
/// 与网页版 Tauri 实现的行为对齐：上一章 / 播放 / 下一章、章节标题与进度、
/// 音色选择（真人主播 / AI 朗读）、倍速、关闭。
library;

import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

import '../../data/models/audio.dart';
import '../../data/models/book.dart';
import '../../data/repositories/settings_repository.dart';
import '../../data/services/audio_cache.dart';
import '../../data/sources/fanqie/audio_api.dart';

typedef ReaderPalette = ({Color bg, Color text, Color secondary, Color border, Color accent});

const List<double> _rates = [0.75, 1, 1.25, 1.5, 2];

class AudioBar extends StatefulWidget {
  const AudioBar({
    super.key,
    required this.bookId,
    required this.bookTitle,
    required this.chapters,
    required this.startChapterId,
    required this.startPara,
    required this.colors,
    required this.onChapter,
    required this.onPoint,
    required this.onClose,
  });

  final String bookId;
  final String bookTitle;
  final List<Chapter> chapters;

  /// 从哪一章开始听
  final String startChapterId;

  /// 从该章第几段开始（段评同款 idx，10000 表示标题）
  final int startPara;

  final ReaderPalette colors;

  /// 听到别的章节时通知阅读页跟过去
  final ValueChanged<String> onChapter;

  /// 每读到一个新段落回调（chapterId, 段评 idx）；用于正文高亮与滚动
  final void Function(String chapterId, int para) onPoint;

  final VoidCallback onClose;

  @override
  State<AudioBar> createState() => _AudioBarState();
}

class _AudioBarState extends State<AudioBar> {
  final AudioPlayer _player = AudioPlayer();
  final List<StreamSubscription<dynamic>> _subs = [];

  List<AudioTone>? _tones;
  String _toneKey = '';
  double _rate = 1;
  late String _chapterId = widget.startChapterId;
  bool _loading = true;
  bool _playing = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  String _error = '';

  List<AudioPoint> _points = const [];
  /// 换章、换音色时作废还在路上的请求
  int _token = 0;
  /// 起播看门狗：3 秒还没拿到时长，多半是系统解不了这个封装
  Timer? _startCheck;

  SettingsRepository get _settings => SettingsRepository.instance;

  Chapter? get _chapter {
    for (final c in widget.chapters) {
      if (c.id == _chapterId) return c;
    }
    return null;
  }

  int get _index => widget.chapters.indexWhere((c) => c.id == _chapterId);

  @override
  void initState() {
    super.initState();
    _rate = _settings.audioRate;
    _bindPlayer();
    _load();
  }

  void _bindPlayer() {
    _subs.add(_player.onDurationChanged.listen((d) {
      if (mounted) setState(() => _duration = d);
    }));
    _subs.add(_player.onPositionChanged.listen((p) {
      if (!mounted) return;
      setState(() => _position = p);
      final ms = p.inMilliseconds;
      for (final point in _points) {
        if (ms >= point.start && ms < point.end) {
          if (point.para != _lastPara) {
            _lastPara = point.para;
            widget.onPoint(_chapterId, point.para);
          }
          break;
        }
      }
    }));
    _subs.add(_player.onPlayerStateChanged.listen((s) {
      if (!mounted) return;
      setState(() {
        _playing = s == PlayerState.playing;
        if (s == PlayerState.playing) _loading = false;
      });
    }));
    _subs.add(_player.onPlayerComplete.listen((_) => _step(1)));
  }

  int _lastPara = -1;

  /// 先取音色列表，再按上次选的音色开播
  Future<void> _load() async {
    try {
      final tones = await AudioApi.instance.tones(widget.bookId);
      if (!mounted) return;
      if (tones.isEmpty) {
        setState(() {
          _tones = const [];
          _loading = false;
          _error = '这本书暂不支持听书';
        });
        return;
      }
      // 默认用 AI 朗读：主播通常比连载慢，最新几章往往还没录
      final saved = _settings.audioToneKey;
      final tone = tones.firstWhere(
        (t) => t.key == saved,
        orElse: () => tones.firstWhere((t) => !t.isNarrator, orElse: () => tones.first),
      );
      setState(() {
        _tones = tones;
        _toneKey = tone.key;
      });
      await _play(_chapterId, widget.startPara, tone);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _tones = const [];
        _loading = false;
        _error = _friendly(e);
      });
    }
  }

  AudioTone? get _tone {
    final list = _tones ?? const <AudioTone>[];
    for (final t in list) {
      if (t.key == _toneKey) return t;
    }
    return list.isEmpty ? null : list.first;
  }

  /// 播放某章，从指定段落开始
  Future<void> _play(String chapterId, int para, AudioTone tone) async {
    final token = ++_token;
    _lastPara = -1;
    await _player.stop();
    if (!mounted) return;
    setState(() {
      _chapterId = chapterId;
      _loading = true;
      _error = '';
      _position = Duration.zero;
      _duration = Duration.zero;
    });

    try {
      final track = await AudioApi.instance.track(
        bookId: widget.bookId,
        chapterId: chapterId,
        tone: tone,
      );
      if (token != _token) return;

      final file = await AudioClipCache.instance.prepare(track);
      if (token != _token) return;

      _points = track.points;

      // 从指定段落开始：找到第一个不早于它的时间点
      final from = para > 0
          ? _points.where((p) => p.para != AudioPoint.titlePara && p.para >= para).firstOrNull
          : null;
      await _player.setReleaseMode(ReleaseMode.stop);
      await _player.play(DeviceFileSource(file.path));
      if (from != null) {
        await _player.seek(Duration(milliseconds: from.start));
      }
      await _applyRate();
      _watchStart(token);
      if (token != _token) return;
      if (chapterId != _chapterId) return;
      widget.onChapter(chapterId);
      if (mounted) setState(() => _loading = false);
    } catch (e) {
      if (token != _token || !mounted) return;
      setState(() {
        _loading = false;
        _playing = false;
        _error = _friendly(e);
      });
    }
  }

  /// 起播后 3 秒还拿不到时长，说明播放器没能解出音频（番茄的音源是 Opus 封装的 MP4，
  /// 个别 Windows 版本没有对应解码器）。这时给出可执行的提示，而不是一直转圈。
  void _watchStart(int token) {
    _startCheck?.cancel();
    _startCheck = Timer(const Duration(seconds: 3), () {
      if (!mounted || token != _token) return;
      if (_duration > Duration.zero) return;
      setState(() {
        _loading = false;
        _error = '系统播放器解不了这一章的音频格式，换一个音色再试';
      });
    });
  }

  String _friendly(Object e) {
    final raw = '$e'.replaceFirst('Bad state: ', '').replaceFirst('Exception: ', '');
    if (raw.contains('主播还没录到')) return raw;
    if (raw.contains('暂不支持本章')) return raw;
    if (raw.contains('解密')) return raw;
    if (raw.contains('空响应') || raw.contains('响应无效')) return '听书接口暂时没有返回内容，稍后重试';
    if (raw.contains('Socket') || raw.contains('timeout') || raw.contains('网络')) return '网络不可用，检查网络后重试';
    return raw;
  }

  Future<void> _applyRate() async {
    try {
      await _player.setPlaybackRate(_rate);
    } catch (_) {
      // 个别平台不支持变速，静默降级成 1x
    }
  }

  /// 上一章 / 下一章
  Future<void> _step(int delta) async {
    final i = _index;
    if (i < 0) return;
    final next = i + delta;
    if (next < 0 || next >= widget.chapters.length) {
      if (mounted) setState(() => _playing = false);
      return;
    }
    final tone = _tone;
    if (tone == null) return;
    widget.onChapter(widget.chapters[next].id);
    await _play(widget.chapters[next].id, 0, tone);
  }

  Future<void> _toggle() async {
    if (_error.isNotEmpty) {
      final tone = _tone;
      if (tone != null) await _play(_chapterId, 0, tone);
      return;
    }
    if (_playing) {
      await _player.pause();
    } else {
      await _player.resume();
    }
  }

  Future<void> _changeTone(String key) async {
    final tone = forKey(key);
    if (tone == null) return;
    setState(() => _toneKey = key);
    _settings.setAudioToneKey(key);
    final point = _points.where((p) => _position.inMilliseconds >= p.start).lastOrNull;
    await _play(_chapterId, point?.para ?? 0, tone);
  }

  AudioTone? forKey(String key) {
    for (final t in _tones ?? const <AudioTone>[]) {
      if (t.key == key) return t;
    }
    return null;
  }

  void _changeRate(double v) {
    setState(() => _rate = v);
    _settings.setAudioRate(v);
    _applyRate();
  }

  @override
  void dispose() {
    _startCheck?.cancel();
    _token++;
    for (final s in _subs) {
      s.cancel();
    }
    _player.dispose();
    super.dispose();
  }

  static String _clock(Duration d) {
    if (d == Duration.zero) return '--:--';
    final m = d.inMinutes;
    final s = d.inSeconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.colors;
    final idx = _index;
    final tones = _tones ?? const <AudioTone>[];

    return Container(
      width: 560,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: Color.alphaBlend(Colors.white.withValues(alpha: 0.6), c.bg),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.border),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.20), blurRadius: 34, offset: const Offset(0, 12)),
          BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 4, offset: const Offset(0, 1)),
        ],
      ),
      child: Row(
        children: [
          _iconButton(Icons.skip_previous, '上一章', idx > 0 ? () => _step(-1) : null, c),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: GestureDetector(
              onTap: tones.isEmpty ? null : _toggle,
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color.lerp(c.accent, Colors.white, 0.18)!, c.accent],
                  ),
                  boxShadow: [BoxShadow(color: c.accent.withValues(alpha: 0.35), blurRadius: 10, offset: const Offset(0, 3))],
                ),
                alignment: Alignment.center,
                child: _loading
                    ? SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2, color: c.bg),
                      )
                    : Icon(_playing ? Icons.pause : Icons.play_arrow, size: 20, color: c.bg),
              ),
            ),
          ),
          _iconButton(Icons.skip_next, '下一章', idx >= 0 && idx < widget.chapters.length - 1 ? () => _step(1) : null, c),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _chapter?.title ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, color: c.text),
                ),
                const SizedBox(height: 2),
                Text(
                  _error.isNotEmpty ? _error : '${_clock(_position)} / ${_clock(_duration)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10.5, color: _error.isNotEmpty ? c.accent : c.secondary),
                ),
              ],
            ),
          ),
          if (tones.isNotEmpty) _toneMenu(tones, c),
          _rateMenu(c),
          _iconButton(Icons.close, '关闭听书', widget.onClose, c),
        ],
      ),
    );
  }

  Widget _iconButton(IconData icon, String tip, VoidCallback? onTap, ReaderPalette c) {
    return Tooltip(
      message: tip,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 30,
          height: 30,
          alignment: Alignment.center,
          child: Icon(icon, size: 17, color: onTap == null ? c.secondary.withValues(alpha: 0.35) : c.secondary),
        ),
      ),
    );
  }

  Widget _toneMenu(List<AudioTone> tones, ReaderPalette c) {
    final narrators = tones.where((t) => t.isNarrator).toList();
    final tts = tones.where((t) => !t.isNarrator).toList();
    final current = _tone;

    return PopupMenuButton<String>(
      tooltip: '音色',
      onSelected: _changeTone,
      color: c.bg,
      position: PopupMenuPosition.over,
      itemBuilder: (context) => [
        if (narrators.isNotEmpty) ...[
          _menuLabel('真人主播', c),
          for (final t in narrators) _menuItem(t.key, t.title, t.description, t.key == _toneKey, c),
        ],
        if (tts.isNotEmpty) ...[
          _menuLabel('AI 朗读', c),
          for (final t in tts) _menuItem(t.key, t.title, t.description, t.key == _toneKey, c),
        ],
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              current?.title ?? '音色',
              style: TextStyle(fontSize: 11.5, color: c.secondary),
            ),
            Icon(Icons.arrow_drop_down, size: 16, color: c.secondary),
          ],
        ),
      ),
    );
  }

  PopupMenuItem<String> _menuItem(String value, String title, String desc, bool active, ReaderPalette c) {
    return PopupMenuItem<String>(
      value: value,
      height: 38,
      child: Row(
        children: [
          SizedBox(
            width: 16,
            child: active ? Icon(Icons.check, size: 13, color: c.accent) : null,
          ),
          Flexible(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: active ? c.accent : c.text),
            ),
          ),
          if (desc.isNotEmpty) ...[
            const SizedBox(width: 8),
            Text(desc, style: TextStyle(fontSize: 10.5, color: c.secondary.withValues(alpha: 0.8))),
          ],
        ],
      ),
    );
  }

  PopupMenuItem<String> _menuLabel(String text, ReaderPalette c) {
    return PopupMenuItem<String>(
      enabled: false,
      height: 26,
      child: Text(text, style: TextStyle(fontSize: 10.5, color: c.secondary)),
    );
  }

  Widget _rateMenu(ReaderPalette c) {
    return PopupMenuButton<double>(
      tooltip: '倍速',
      onSelected: _changeRate,
      color: c.bg,
      position: PopupMenuPosition.over,
      itemBuilder: (context) => [
        for (final r in _rates)
          PopupMenuItem<double>(
            value: r,
            height: 34,
            child: Row(
              children: [
                SizedBox(width: 16, child: r == _rate ? Icon(Icons.check, size: 13, color: c.accent) : null),
                Text('${r}x', style: TextStyle(fontSize: 12, color: r == _rate ? c.accent : c.text)),
              ],
            ),
          ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('${_rate}x', style: TextStyle(fontSize: 11.5, color: c.secondary)),
            Icon(Icons.arrow_drop_down, size: 16, color: c.secondary),
          ],
        ),
      ),
    );
  }
}

/// 让 `firstOrNull` / `lastOrNull` 在未引入 collection 时也能用
extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
  T? get lastOrNull => isEmpty ? null : last;
}

/// 听书时的段落是否可用：这本书、这一章能不能读出音频（供阅读页判断是否显示入口）
bool audioSupportedPlatform() => Platform.isWindows || Platform.isMacOS || Platform.isLinux;
