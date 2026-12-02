/// 短剧：题材入口 + 搜索 + 竖版封面墙。
///
/// 短剧的播放流由官方 App 的播放器 SDK 用 vid 另取，HTTP 层不下发地址，
/// 所以这一页负责「找到剧、看简介、挑集」，播放这一环在详情页会说明清楚。
library;

import 'package:flutter/material.dart';

import '../../data/models/drama.dart';
import '../../data/repositories/drama_repository.dart';
import '../../data/sources/fanqie/drama_api.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/widgets/common.dart';
import 'drama_detail_page.dart';

class DramaPage extends StatefulWidget {
  const DramaPage({super.key});

  @override
  State<DramaPage> createState() => _DramaPageState();
}

class _DramaPageState extends State<DramaPage> with AutomaticKeepAliveClientMixin {
  final TextEditingController _controller = TextEditingController();

  /// 常用题材，点一下直接搜
  static const List<String> _topics = ['总裁', '重生', '战神', '甜宠', '逆袭', '穿越', '复仇', '神医'];

  List<Drama> _list = const [];
  bool _loading = false;
  bool _searched = false;
  String? _error;
  String _keyword = '';

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _loadFeatured();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _loadFeatured() async {
    setState(() {
      _loading = true;
      _error = null;
      _searched = false;
      _keyword = '';
    });
    try {
      final list = await DramaRepository.instance.featured();
      if (!mounted) return;
      setState(() {
        _list = list;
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

  Future<void> _search([String? word]) async {
    final query = (word ?? _controller.text).trim();
    if (query.isEmpty) {
      await _loadFeatured();
      return;
    }
    if (word != null) _controller.text = word;
    setState(() {
      _loading = true;
      _searched = true;
      _keyword = query;
      _error = null;
    });
    try {
      final res = await DramaApi.instance.search(query);
      if (!mounted) return;
      setState(() {
        _list = res.list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _list = const [];
        _error = '$e'.replaceFirst('HttpError: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text('短剧', style: serifStyle(size: 27, weight: FontWeight.w600, color: c.textPrimary)),
            const SizedBox(width: 10),
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                _searched ? '「$_keyword」的结果' : '按题材聚合的热门',
                style: TextStyle(fontSize: 11.5, color: c.textSecondary),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 40,
                child: TextField(
                  controller: _controller,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _search(),
                  onChanged: (_) => setState(() {}),
                  style: TextStyle(fontSize: 13.5, color: c.textPrimary),
                  decoration: InputDecoration(
                    hintText: '搜剧名、题材或主演',
                    prefixIcon: const Icon(Icons.search, size: 17),
                    suffixIcon: _controller.text.isEmpty
                        ? null
                        : GestureDetector(
                            onTap: () {
                              _controller.clear();
                              setState(() {});
                            },
                            child: Icon(Icons.close, size: 15, color: c.textSecondary),
                          ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            AppButton(label: '搜索', dense: true, busy: _loading, onPressed: () => _search()),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 28,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              PillTab(
                label: '热门',
                active: !_searched,
                onTap: _loadFeatured,
              ),
              const SizedBox(width: 6),
              for (final t in _topics) ...[
                PillTab(
                  label: t,
                  active: _searched && _keyword == t,
                  onTap: () => _search(t),
                ),
                const SizedBox(width: 6),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        Expanded(child: _body(c)),
      ],
    );
  }

  Widget _body(AppColors c) {
    if (_loading) {
      return GridView.builder(
        padding: const EdgeInsets.only(bottom: 24),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 156,
          mainAxisSpacing: 16,
          crossAxisSpacing: 14,
          childAspectRatio: 0.60,
        ),
        itemCount: 12,
        itemBuilder: (_, __) => const _DramaCardSkeleton(),
      );
    }
    if (_error != null) {
      return EmptyState(
        title: '短剧没加载出来',
        description: _error,
        action: AppButton(label: '重试', dense: true, onPressed: _searched ? () => _search() : _loadFeatured),
      );
    }
    if (_list.isEmpty) {
      return EmptyState(
        title: _searched ? '没找到这部剧' : '暂时没有短剧',
        description: _searched ? '换个剧名或题材再试试' : '稍后再试，或直接搜剧名',
      );
    }
    return GridView.builder(
      padding: const EdgeInsets.only(bottom: 24),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 156,
        mainAxisSpacing: 16,
        crossAxisSpacing: 14,
        childAspectRatio: 0.60,
      ),
      itemCount: _list.length,
      itemBuilder: (context, index) {
        final drama = _list[index];
        return _DramaCard(
          drama: drama,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => DramaDetailPage(dramaId: drama.id, preview: drama)),
          ),
        );
      },
    );
  }
}

class _DramaCard extends StatefulWidget {
  const _DramaCard({required this.drama, required this.onTap});

  final Drama drama;
  final VoidCallback onTap;

  @override
  State<_DramaCard> createState() => _DramaCardState();
}

class _DramaCardState extends State<_DramaCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final d = widget.drama;
    final subtitle = d.playCountText.isNotEmpty
        ? d.playCountText
        : (d.episodeCount > 0 ? '共 ${d.episodeCount} 集' : d.category);

    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      transform: Matrix4.translationValues(0, _hover ? -3 : 0, 0),
                      child: BookCover(url: d.cover, title: d.title, radius: 10),
                    ),
                  ),
                  if (d.episodeCount > 0)
                    Positioned(
                      right: 6,
                      bottom: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.62),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          '全 ${d.episodeCount} 集',
                          style: const TextStyle(fontSize: 9.5, color: Colors.white),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              d.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.35,
                color: _hover ? c.accent : c.textPrimary,
                fontWeight: FontWeight.w500,
              ),
            ),
            if (subtitle.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 10.5, color: c.textSecondary),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DramaCardSkeleton extends StatelessWidget {
  const _DramaCardSkeleton();

  @override
  Widget build(BuildContext context) => const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Skeleton(width: double.infinity, height: double.infinity, radius: 10)),
          SizedBox(height: 8),
          Skeleton(width: double.infinity, height: 11, radius: 3),
          SizedBox(height: 5),
          Skeleton(width: 60, height: 9, radius: 3),
        ],
      );
}
