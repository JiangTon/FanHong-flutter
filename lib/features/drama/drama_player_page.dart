/// 短剧内置播放器：应用内取播放地址并直接播放，不跳外部浏览器。
///
/// 播放地址来自官网网页播放通道（约 6 分钟有效），交给 media_kit（libmpv）
/// 在本地解码。支持进度拖动、暂停、倍速、上下集、键盘快捷键。
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart' as mk;
import 'package:media_kit_video/media_kit_video.dart' as mkv;

import '../../core/desktop_window.dart';
import '../../core/net/http.dart';
import '../../data/models/drama.dart';
import '../../data/repositories/hongguo_repository.dart';

class DramaPlayerPage extends StatefulWidget {
  const DramaPlayerPage({
    super.key,
    required this.drama,
    required this.episodes,
    required this.index,
  });

  final Drama drama;
  final List<DramaEpisode> episodes;
  final int index;

  @override
  State<DramaPlayerPage> createState() => _DramaPlayerPageState();
}

class _DramaPlayerPageState extends State<DramaPlayerPage> {
  late int _index;
  late final mk.Player _player;
  late final mkv.VideoController _controller;

  String? _error;
  bool _busy = true;
  bool _controlsVisible = true;
  double _rate = 1.0;
  final List<double> _rates = [0.75, 1.0, 1.25, 1.5, 2.0];

  @override
  void initState() {
    super.initState();
    _index = widget.index;
    mk.MediaKit.ensureInitialized();
    _player = mk.Player(
      configuration: const mk.PlayerConfiguration(
        title: '番红 · 短剧',
        osc: false, // 用自己写的控制条
      ),
    );
    _controller = mkv.VideoController(_player);
    _openCurrent();
  }

  Future<void> _openCurrent() async {
    if (widget.episodes.isEmpty) {
      setState(() {
        _error = '这部剧没有可播放的分集';
        _busy = false;
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final ep = widget.episodes[_index];
      final url = await HongguoRepository.instance.playUrl(ep.id);
      if (url == null || url.isEmpty) {
        throw HttpError('没有拿到播放地址，请检查网络');
      }
      await _player.open(mk.Media(url));
      await _player.setRate(_rate);
      await _player.play();
      if (mounted) setState(() => _busy = false);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = '$e'.replaceFirst('HttpError: ', '');
        });
      }
    }
  }

  Future<void> _switchEpisode(int delta) async {
    final next = _index + delta;
    if (next < 0 || next >= widget.episodes.length) return;
    setState(() => _index = next);
    await _openCurrent();
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Focus(
        autofocus: true,
        onKeyEvent: (node, event) => _onKey(event),
        child: Stack(
          children: [
            Positioned.fill(child: _videoArea()),
            if (_controlsVisible) Positioned.fill(child: _controls()),
            if (_busy) const Center(child: CircularProgressIndicator(color: Colors.white70)),
            if (_error != null && !_busy) _errorPanel(),
            // 播放页同样是整页路由，盖住了主界面的无边框窗口拖动区。
            // 控制条收起时也要能拖，所以这条放在最上层；右侧 112 避开关闭按钮。
            if (Platform.isWindows || Platform.isLinux)
              Positioned(
                top: 0,
                left: 0,
                right: 112,
                height: 32,
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onPanStart: (_) => DesktopWindow.startDragging(),
                  onDoubleTap: DesktopWindow.toggleMaximize,
                ),
              ),
          ],
        ),
      ),
    );
  }

  KeyEventResult _onKey(KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.escape ||
        event.logicalKey == LogicalKeyboardKey.goBack) {
      Navigator.of(context).maybePop();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.space) {
      _player.state.playing ? _player.pause() : _player.play();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
      _player.seek(_player.state.position - const Duration(seconds: 10));
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
      _player.seek(_player.state.position + const Duration(seconds: 10));
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      _switchEpisode(-1);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      _switchEpisode(1);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Widget _videoArea() {
    return GestureDetector(
      onTap: () => setState(() => _controlsVisible = !_controlsVisible),
      child: Container(
        color: Colors.black,
        alignment: Alignment.center,
        child: mkv.Video(
          controller: _controller,
          fit: BoxFit.contain,
          fill: Colors.black,
          // media_kit 默认会叠一层 AdaptiveVideoControls，和下面自绘的控制条重复。
          // osc:false 只关 mpv 的 OSC，这层要在 Video  widget 上关。
          controls: (_) => const SizedBox.shrink(),
        ),
      ),
    );
  }

  Widget _controls() {
    final ep = widget.episodes.isNotEmpty ? widget.episodes[_index] : null;
    return Stack(
      children: [
        // 顶部渐变 + 标题栏
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xCC000000), Color(0x00000000)],
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 36),
              child: Row(
                children: [
                  _circleBtn(Icons.arrow_back, () => Navigator.of(context).maybePop()),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.drama.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          ep?.title ?? '第 ${_index + 1} 集',
                          style: const TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  // 右上角关闭：关掉播放器回到详情页（栈里播放器是详情页 push 上来的）
                  _circleBtn(Icons.close, () => Navigator.of(context).maybePop()),
                ],
              ),
            ),
          ),
        ),
        // 中间大播放/暂停
        Center(
          child: StreamBuilder<bool>(
            stream: _player.stream.playing,
            initialData: _player.state.playing,
            builder: (context, snap) {
              final playing = snap.data ?? false;
              return IconButton(
                iconSize: 56,
                color: Colors.white.withValues(alpha: 0.85),
                icon: Icon(playing ? Icons.pause_circle_outline : Icons.play_circle_outline),
                onPressed: () => playing ? _player.pause() : _player.play(),
              );
            },
          ),
        ),
        // 底部控制条
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [Color(0xDD000000), Color(0x00000000)],
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 36, 24, 20),
              child: Column(
                children: [
                  _seekBar(),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      _circleBtn(Icons.replay_10, () => _player.seek(_player.state.position - const Duration(seconds: 10))),
                      const SizedBox(width: 8),
                      _circleBtn(Icons.play_arrow_rounded, () => _player.play()),
                      _circleBtn(Icons.pause_rounded, () => _player.pause()),
                      const SizedBox(width: 8),
                      _circleBtn(Icons.forward_10, () => _player.seek(_player.state.position + const Duration(seconds: 10))),
                      const Spacer(),
                      _rateButton(),
                      const SizedBox(width: 8),
                      _circleBtn(Icons.skip_previous_rounded, _index > 0 ? () => _switchEpisode(-1) : null),
                      _circleBtn(Icons.skip_next_rounded,
                          _index < widget.episodes.length - 1 ? () => _switchEpisode(1) : null),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _seekBar() {
    return StreamBuilder<Duration>(
      stream: _player.stream.duration,
      initialData: _player.state.duration,
      builder: (context, durationSnap) {
        final duration = durationSnap.data ?? Duration.zero;
        return StreamBuilder<Duration>(
          stream: _player.stream.position,
          initialData: _player.state.position,
          builder: (context, positionSnap) {
            final position = positionSnap.data ?? Duration.zero;
            final max = duration.inMilliseconds.toDouble();
            final value = max > 0 ? position.inMilliseconds.clamp(0, duration.inMilliseconds).toDouble() : 0.0;
            return Column(
              children: [
                SliderTheme(
                  data: SliderThemeData(
                    trackHeight: 3,
                    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                    overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                    activeTrackColor: Colors.white,
                    inactiveTrackColor: Colors.white30,
                    thumbColor: Colors.white,
                  ),
                  child: Slider(
                    value: value,
                    max: max > 0 ? max : 1,
                    onChanged: max > 0 ? (v) => _player.seek(Duration(milliseconds: v.toInt())) : null,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(_fmt(position), style: const TextStyle(color: Colors.white70, fontSize: 11)),
                      Text(_fmt(duration), style: const TextStyle(color: Colors.white70, fontSize: 11)),
                    ],
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _rateButton() {
    return TextButton(
      onPressed: () async {
        final i = _rates.indexOf(_rate);
        _rate = _rates[(i + 1) % _rates.length];
        await _player.setRate(_rate);
        if (mounted) setState(() {});
      },
      child: Text('${_rate.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '')}x',
          style: const TextStyle(color: Colors.white, fontSize: 12)),
    );
  }

  Widget _circleBtn(IconData icon, VoidCallback? onPressed) => IconButton(
        icon: Icon(icon),
        color: Colors.white,
        disabledColor: Colors.white30,
        iconSize: 22,
        onPressed: onPressed,
      );

  Widget _errorPanel() {
    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 420),
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: const Color(0xDD1B1A18),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white24),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, color: Colors.white70, size: 32),
            const SizedBox(height: 12),
            Text(_error ?? '', textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 13)),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _openCurrent,
              child: const Text('重试'),
            ),
          ],
        ),
      ),
    );
  }

  static String _fmt(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }
}
