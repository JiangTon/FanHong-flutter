/// 短剧详情：红果官网下发的简介、演员、选集；播放地址内置解析。
///
/// 数据来自官网 SSR，播放地址走官网网页播放通道（应用内直接请求），
/// 拿到明文 mp4 后用应用内置的 media_kit 播放器直接播放，不跳外部浏览器。
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/desktop_window.dart';
import '../../data/models/drama.dart';
import '../../data/repositories/hongguo_repository.dart';
import 'drama_player_page.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/widgets/common.dart';

class DramaDetailPage extends StatefulWidget {
  const DramaDetailPage({super.key, required this.dramaId, this.preview});

  final String dramaId;

  /// 列表里已经有概要时先拿来占位，避免进页面先白屏
  final Drama? preview;

  @override
  State<DramaDetailPage> createState() => _DramaDetailPageState();
}

class _DramaDetailPageState extends State<DramaDetailPage> {
  Drama? _drama;
  List<DramaEpisode> _episodes = const [];
  bool _loading = true;
  String? _error;
  bool _introExpanded = false;

  @override
  void initState() {
    super.initState();
    _drama = widget.preview;
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final drama = await HongguoRepository.instance.detail(widget.dramaId, preview: widget.preview);
      if (!mounted) return;
      setState(() {
        _drama = drama;
        _episodes = HongguoRepository.instance.episodes(drama);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e'.replaceFirst('HttpError: ', '');
      });
    }
  }

  /// 跳内置播放页，不依赖外部浏览器
  void _openPlayer([String? episodeId]) {
    if (_episodes.isEmpty) {
      showToast(context, '这一部剧还没有可播放的分集');
      return;
    }
    final target = episodeId ?? _episodes.first.id;
    final index = _episodes.indexWhere((e) => e.id == target);
    final drama = _drama ?? Drama(id: widget.dramaId, title: '短剧');
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DramaPlayerPage(
          drama: drama,
          episodes: _episodes,
          index: index < 0 ? 0 : index,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final drama = _drama;
    return Scaffold(
      backgroundColor: c.bgPrimary,
      body: Column(
        children: [
          _header(c, drama),
          Divider(height: 1, color: c.border),
          Expanded(
            child: _loading && drama == null
                ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                : _error != null && drama == null
                    ? EmptyState(
                        title: '这部剧没打开',
                        description: _error,
                        action: AppButton(label: '重试', dense: true, onPressed: _load),
                      )
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
                        children: [
                          _introBlock(c, drama),
                          const SizedBox(height: 22),
                          _episodesBlock(c),
                        ],
                      ),
          ),
        ],
      ),
    );
  }

  Widget _header(AppColors c, Drama? drama) {
    return Stack(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 20, 10),
          child: Row(
            children: [
              IconAction(icon: Icons.arrow_back, onPressed: () => Navigator.of(context).maybePop()),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  drama?.title ?? '短剧',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: serifStyle(size: 15.5, weight: FontWeight.w600, color: c.textPrimary),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: AppButton(
                  label: '播放',
                  dense: true,
                  icon: Icons.play_arrow_rounded,
                  onPressed: _openPlayer,
                ),
              ),
              if (drama != null && drama.id.isNotEmpty)
                IconAction(
                  icon: Icons.link,
                  tooltip: '复制剧集编号',
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: drama.id));
                    if (mounted) showToast(context, '已复制编号 ${drama.id}');
                  },
                ),
            ],
          ),
        ),
        // 短剧详情也是整页路由，盖住了主界面的无边框窗口拖动区，这里补一条。
        // 右侧 112 留给页面自己的「复制编号」按钮，别和它抢点击。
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
    );
  }

  Widget _introBlock(AppColors c, Drama? drama) {
    if (drama == null) return const SizedBox.shrink();
    final intro = drama.intro.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 126,
              height: 196,
              child: DecoratedBox(
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(Radiuses.sm), boxShadow: c.shadowMd),
                child: CoverSheen(child: BookCover(url: drama.cover, title: drama.title, showTitle: false)),
              ),
            ),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    drama.title,
                    style: serifStyle(size: 19, weight: FontWeight.w600, color: c.textPrimary),
                  ),
                  const SizedBox(height: 10),
                  _meta(c, '题材', drama.category),
                  _meta(c, '集数', drama.episodeCount > 0 ? '${drama.episodeCount} 集' : '—'),
                  _meta(c, '评分', drama.score.isNotEmpty ? '${drama.score} 分' : drama.playCountText),
                  _meta(c, '热度', drama.heatText),
                  _meta(c, '主演', drama.roles.join('、')),
                  _meta(c, '出品', drama.producer),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      if (drama.rank > 0) _chip(c, '榜单第 ${drama.rank} 名'),
                      if (drama.episodeCount > 0) _chip(c, '全 ${drama.episodeCount} 集'),
                      if (_episodes.isNotEmpty) _chip(c, '可看 ${_episodes.length} 集'),
                      for (final tag in drama.tags.take(3)) _chip(c, tag),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        if (intro.isNotEmpty) ...[
          const SizedBox(height: 18),
          Text('简介', style: serifStyle(size: 15, weight: FontWeight.w600, color: c.textPrimary)),
          const SizedBox(height: 6),
          Text(
            intro,
            maxLines: _introExpanded ? null : 3,
            overflow: _introExpanded ? null : TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, height: 1.85, color: c.textSecondary),
          ),
          if (intro.length > 80)
            GestureDetector(
              onTap: () => setState(() => _introExpanded = !_introExpanded),
              child: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  _introExpanded ? '收起' : '展开',
                  style: TextStyle(fontSize: 11.5, color: c.accent),
                ),
              ),
            ),
        ],
      ],
    );
  }

  Widget _episodesBlock(AppColors c) {
    if (_episodes.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('选集', style: serifStyle(size: 15, weight: FontWeight.w600, color: c.textPrimary)),
          const SizedBox(height: 8),
          Text(
            _loading ? '正在取剧集…' : '这部剧暂时没有返回剧集列表。',
            style: TextStyle(fontSize: 11.5, color: c.textSecondary),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text('选集', style: serifStyle(size: 15, weight: FontWeight.w600, color: c.textPrimary)),
            const SizedBox(width: 8),
            Text('共 ${_episodes.length} 集', style: TextStyle(fontSize: 11, color: c.textSecondary)),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final ep in _episodes)
              _EpisodeChip(episode: ep, onTap: () => _showEpisode(ep)),
          ],
        ),
        const SizedBox(height: 16),
        AppButton(
          label: '播放第一集',
          icon: Icons.play_arrow_rounded,
          dense: true,
          onPressed: () => _openPlayer(),
        ),
        const SizedBox(height: 10),
        Text(
          '播放地址由官网网页播放通道在应用内解析，点上方按钮在应用内置播放器里观看，'
          '支持拖动进度、倍速、上下集切换，不跳外部浏览器。',
          style: TextStyle(fontSize: 10.5, height: 1.8, color: c.textSecondary.withValues(alpha: 0.8)),
        ),
      ],
    );
  }

  Future<void> _showEpisode(DramaEpisode ep) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: context.colors.bgPrimary,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (context) => _EpisodeSheet(episode: ep, onPlay: () => _openPlayer(ep.id)),
    );
  }

  Widget _meta(AppColors c, String label, String value) {
    if (value.trim().isEmpty || value.trim() == '—') return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 34,
            child: Text(label, style: TextStyle(fontSize: 11, color: c.textSecondary)),
          ),
          Expanded(
            child: Text(value, style: TextStyle(fontSize: 11.5, height: 1.5, color: c.textPrimary)),
          ),
        ],
      ),
    );
  }

  Widget _chip(AppColors c, String text) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: c.bgCard,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: c.border),
        ),
        child: Text(text, style: TextStyle(fontSize: 10.5, color: c.textSecondary)),
      );
}

class _EpisodeChip extends StatefulWidget {
  const _EpisodeChip({required this.episode, required this.onTap});

  final DramaEpisode episode;
  final VoidCallback onTap;

  @override
  State<_EpisodeChip> createState() => _EpisodeChipState();
}

class _EpisodeChipState extends State<_EpisodeChip> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final ep = widget.episode;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          width: 64,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: _hover ? c.accentSoft : c.bgCard,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: _hover ? c.accent.withValues(alpha: 0.5) : c.border),
          ),
          child: Text(
            ep.label.replaceAll('第', '').replaceAll('集', ''),
            style: TextStyle(
              fontSize: 12,
              color: _hover ? c.accent : c.textPrimary,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

/// 单集面板：展示官网下发的分集编号 + 应用内播放入口
class _EpisodeSheet extends StatelessWidget {
  const _EpisodeSheet({required this.episode, required this.onPlay});

  final DramaEpisode episode;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final ep = episode;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 18, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(ep.label, style: serifStyle(size: 16, weight: FontWeight.w600, color: c.textPrimary)),
              const Spacer(),
              IconAction(icon: Icons.close, onPressed: () => Navigator.of(context).pop()),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            '点下方按钮在应用内播放这一集，可拖动进度、倍速、切换上下集。',
            style: TextStyle(fontSize: 12, height: 1.7, color: c.textSecondary),
          ),
          const SizedBox(height: 8),
          SelectableText('分集编号 ${ep.id}', style: TextStyle(fontSize: 10.5, color: c.textTertiary)),
          const SizedBox(height: 12),
          AppButton(
            label: '播放这一集',
            icon: Icons.play_arrow_rounded,
            dense: true,
            onPressed: () {
              Navigator.of(context).pop();
              onPlay();
            },
          ),
          const SizedBox(height: 16),
          Text(
            '官网网页播放器通道直接下发明文 MP4 地址，无需签名或设备注册；'
            '播放由应用内置播放器完成，不跳外部浏览器。',
            style: TextStyle(fontSize: 10.5, height: 1.85, color: c.textSecondary.withValues(alpha: 0.85)),
          ),
        ],
      ),
    );
  }
}
