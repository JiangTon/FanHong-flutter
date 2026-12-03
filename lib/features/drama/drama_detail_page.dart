/// 短剧详情：简介、主演、评分、选集。
///
/// 两种来源分开处理：
/// - 红果官网（isWeb）：详情与分集 vid 来自 SSR，HTTP 层不给播放地址，
///   但官网 `/player/<series_id>` 播放页是真实可用的，提供浏览器入口。
/// - 番茄 App 网关：单集可解出视频模型，点开是信息面板（时长/清晰度/vid）。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/models/drama.dart';
import '../../data/repositories/drama_repository.dart';
import '../../data/repositories/hongguo_repository.dart';
import '../../data/sources/fanqie/hongguo_web_api.dart';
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

  bool get _isWeb => widget.preview?.isWeb ?? false;

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (_isWeb) {
        final drama = await HongguoRepository.instance.detail(widget.dramaId, preview: widget.preview);
        final episodes = await HongguoRepository.instance.episodes(drama);
        if (!mounted) return;
        setState(() {
          _drama = drama;
          _episodes = episodes;
          _loading = false;
        });
      } else {
        final results = await Future.wait([
          DramaRepository.instance.detail(widget.dramaId),
          DramaRepository.instance.episodes(widget.dramaId),
        ]);
        if (!mounted) return;
        setState(() {
          _drama = results[0] as Drama;
          _episodes = results[1] as List<DramaEpisode>;
          _loading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e'.replaceFirst('HttpError: ', '');
      });
    }
  }

  Future<void> _openPlayer() async {
    final url = HongguoWebApi.playerUrl(widget.dramaId);
    final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    if (!ok && mounted) showToast(context, '没能打开浏览器，请手动访问官网播放页');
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
    return Padding(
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
          if (_isWeb)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: AppButton(
                label: '在浏览器观看',
                dense: true,
                icon: Icons.open_in_new,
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
              _EpisodeChip(
                episode: ep,
                onTap: () => _showEpisode(ep),
              ),
          ],
        ),
        const SizedBox(height: 16),
        if (_isWeb) ...[
          AppButton(
            label: '在浏览器打开官方播放页',
            icon: Icons.open_in_new,
            dense: true,
            onPressed: _openPlayer,
          ),
          const SizedBox(height: 10),
        ],
        Text(
          _isWeb
              ? '官网只下发每集的视频编号（vid），播放地址由官方播放器在页面里换取。'
                  '桌面客户端不内嵌官方播放器，点上方按钮可在浏览器中观看。'
              : '播放由番茄客户端的播放器通道提供，桌面端拿到的是每集的视频编号，'
                  '没有可直接播放的地址。这里可以查看每集的时长与清晰度。',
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
      builder: (context) => _EpisodeSheet(
        dramaId: widget.dramaId,
        episode: ep,
        cover: _drama?.cover ?? '',
        web: _isWeb,
      ),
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

/// 单集信息面板
class _EpisodeSheet extends StatefulWidget {
  const _EpisodeSheet({required this.dramaId, required this.episode, required this.cover, required this.web});

  final String dramaId;
  final DramaEpisode episode;
  final String cover;
  final bool web;

  @override
  State<_EpisodeSheet> createState() => _EpisodeSheetState();
}

class _EpisodeSheetState extends State<_EpisodeSheet> {
  DramaVideo? _video;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    if (!widget.web) _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final video = await DramaRepository.instance.video(widget.dramaId, widget.episode.id);
      if (!mounted) return;
      setState(() {
        _video = video;
        _loading = false;
        _failed = video == null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  Future<void> _openPlayer() async {
    await launchUrl(Uri.parse(HongguoWebApi.playerUrl(widget.dramaId)), mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final ep = widget.episode;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 18, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(ep.label, style: serifStyle(size: 16, weight: FontWeight.w600, color: c.textPrimary)),
              const SizedBox(width: 10),
              if (ep.needPay)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: c.accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text('需付费', style: TextStyle(fontSize: 10, color: c.accent)),
                ),
              const Spacer(),
              IconAction(icon: Icons.close, onPressed: () => Navigator.of(context).pop()),
            ],
          ),
          const SizedBox(height: 14),
          if (widget.web) ...[
            Text(
              '这一集的视频编号（vid）由官网下发，播放地址在官方播放页里换取。',
              style: TextStyle(fontSize: 12, height: 1.7, color: c.textSecondary),
            ),
            const SizedBox(height: 8),
            SelectableText('vid ${ep.id}', style: TextStyle(fontSize: 10.5, color: c.textTertiary)),
            const SizedBox(height: 12),
            AppButton(
              label: '在浏览器观看这一部',
              icon: Icons.open_in_new,
              dense: true,
              onPressed: _openPlayer,
            ),
          ] else if (_loading)
            Row(
              children: [
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 10),
                Text('正在取这一集的视频信息…', style: TextStyle(fontSize: 12, color: c.textSecondary)),
              ],
            )
          else if (_failed)
            Text(
              '这一集没有返回可用的视频信息，可能是会员集或已下架。',
              style: TextStyle(fontSize: 12, height: 1.7, color: c.textSecondary),
            )
          else
            _videoInfo(c, _video!),
          const SizedBox(height: 16),
          Text(
            widget.web
                ? '官网播放页在浏览器中打开后即可选集观看；桌面客户端只展示元数据，不内嵌官方播放器。'
                : '番茄把播放地址交给客户端的播放器 SDK 用视频编号换取，接口层不直接给地址；'
                    '所以这个客户端能浏览剧集与每集信息，播放仍在官方 App 里完成。',
            style: TextStyle(fontSize: 10.5, height: 1.85, color: c.textSecondary.withValues(alpha: 0.85)),
          ),
        ],
      ),
    );
  }

  Widget _videoInfo(AppColors c, DramaVideo video) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _badge(c, '时长', video.durationText.isEmpty ? '—' : video.durationText),
            _badge(c, '清晰度', video.qualityText.isEmpty ? '—' : video.qualityText),
            _badge(c, '画面', video.width > 0 ? '${video.width}×${video.height}' : '—'),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: SelectableText(
                '视频编号 ${video.vid}',
                style: TextStyle(fontSize: 10.5, color: c.textSecondary),
              ),
            ),
            AppButton(
              label: '复制编号',
              dense: true,
              kind: AppButtonKind.ghost,
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: video.vid));
                if (mounted) showToast(context, '已复制');
              },
            ),
          ],
        ),
      ],
    );
  }

  Widget _badge(AppColors c, String label, String value) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: c.bgCard,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: c.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('$label ', style: TextStyle(fontSize: 10.5, color: c.textSecondary)),
            Text(value, style: TextStyle(fontSize: 11.5, color: c.textPrimary, fontWeight: FontWeight.w500)),
          ],
        ),
      );
}
