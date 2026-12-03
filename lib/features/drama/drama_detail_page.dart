/// 短剧详情：走 hongguo-web 的简介、演员、选集与播放。
///
/// 数据来自本机 hongguo-web 服务；播放地址由它的 /api/play 解析，
/// 在浏览器打开本地流地址即可观看（服务端已完成签名/解密/转码）。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/models/drama.dart';
import '../../data/repositories/hongguo_repository.dart';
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

  Future<void> _openPlayer([String? episodeId]) async {
    final target = episodeId ?? (_episodes.isNotEmpty ? _episodes.first.id : '');
    if (target.isEmpty) {
      if (mounted) showToast(context, '这一部剧还没有可播放的分集');
      return;
    }
    try {
      final url = await HongguoRepository.instance.playUrl(target);
      if (url == null || url.isEmpty) {
        if (mounted) showToast(context, '没有拿到播放地址，请检查 hongguo-web 服务');
        return;
      }
      final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      if (!ok && mounted) showToast(context, '没能打开浏览器');
    } catch (e) {
      if (mounted) showToast(context, '$e'.replaceFirst('HttpError: ', ''));
    }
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
          '播放地址由本机 hongguo-web 服务解析（签名、解密、转码都在它那边完成），'
          '点上方按钮会在浏览器中播放。需要先启动 hongguo-web 服务。',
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
      builder: (context) => _EpisodeSheet(dramaId: widget.dramaId, episode: ep),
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

/// 单集面板：展示官网下发的 vid + 浏览器播放入口
class _EpisodeSheet extends StatelessWidget {
  const _EpisodeSheet({required this.dramaId, required this.episode});

  final String dramaId;
  final DramaEpisode episode;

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
            '播放地址由本机 hongguo-web 服务解析，点下方按钮在浏览器中播放这一集。',
            style: TextStyle(fontSize: 12, height: 1.7, color: c.textSecondary),
          ),
          const SizedBox(height: 8),
          SelectableText('分集编号 ${ep.id}', style: TextStyle(fontSize: 10.5, color: c.textTertiary)),
          const SizedBox(height: 12),
          AppButton(
            label: '播放这一集',
            icon: Icons.play_arrow_rounded,
            dense: true,
            onPressed: () async {
              try {
                final url = await HongguoRepository.instance.playUrl(ep.id);
                if (url == null || url.isEmpty) {
                  if (context.mounted) showToast(context, '没有拿到播放地址');
                  return;
                }
                await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
              } catch (e) {
                if (context.mounted) showToast(context, '$e'.replaceFirst('HttpError: ', ''));
              }
            },
          ),
          const SizedBox(height: 16),
          Text(
            '服务端已完成签名、CENC 解密与转码，浏览器拿到的是标准 MP4 / HLS。'
            '需要先启动 hongguo-web 服务。',
            style: TextStyle(fontSize: 10.5, height: 1.85, color: c.textSecondary.withValues(alpha: 0.85)),
          ),
        ],
      ),
    );
  }
}
