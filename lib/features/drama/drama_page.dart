/// 短剧：红果官网分类 / 榜单 / 搜索 + 竖版封面墙（全部内置，无外部依赖）。
///
/// 所有数据都来自 hongguoduanju.com：
/// - 推荐页走官网分类 SSR，四个榜单走官网榜单页；
/// - 搜索框 / 题材词走官网搜索 API；
/// - 详情与分集 vid 来自官网详情 SSR；
/// - 播放地址来自官网网页播放通道，用系统播放器播放。
///
/// 版式照规范走：频道切换与题材词分两排（频道是「去哪看」，题材是「搜什么」），
/// 竖版封面 9:16，鼠标悬停压暗出播放钮。
library;

import 'package:flutter/material.dart';

import '../../data/models/drama.dart';
import '../../data/repositories/hongguo_repository.dart';
import '../../data/sources/fanqie/hongguo_web_api.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/widgets/common.dart';
import 'drama_detail_page.dart';

/// 频道：0 是官网分类推荐，其后依次是四个榜单
class _Channel {
  const _Channel(this.label, this.rankId);

  final String label;

  /// 为空表示官网分类推荐，否则是榜单路由
  final String? rankId;

  static const List<_Channel> all = [
    _Channel('热门', null),
    _Channel('短剧热播', 'hot-drama'),
    _Channel('真人剧', 'hot-real-drama'),
    _Channel('漫剧', 'hot-comic-drama'),
    _Channel('AI 剧', 'hot-ai-drama'),
  ];
}

class DramaPage extends StatefulWidget {
  const DramaPage({super.key});

  @override
  State<DramaPage> createState() => _DramaPageState();
}

class _DramaPageState extends State<DramaPage> with AutomaticKeepAliveClientMixin {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focus = FocusNode();

  /// 常用题材，点一下直接搜
  static const List<String> _topics = ['总裁', '重生', '战神', '甜宠', '逆袭', '穿越', '复仇', '神医'];

  int _channel = 0;
  int _page = 1;
  int _totalPages = 1;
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
    _focus.addListener(() => setState(() {}));
    _loadChannel();
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// 把异常转成给用户看的短句（超时是这里最常见的挂起场景）
  String _friendlyError(Object e) {
    final text = '$e';
    if (text.contains('TimeoutException') || text.contains('timeout')) {
      return '连接红果官网超时，请检查网络后重试';
    }
    return text.replaceFirst('HttpError: ', '');
  }

  Future<void> _loadChannel({bool refresh = false}) async {
    final channel = _Channel.all[_channel];
    setState(() {
      _loading = true;
      _error = null;
      _searched = false;
      _keyword = '';
      _page = 1;
    });
    try {
      final HongguoPage page;
      if (channel.rankId == null) {
        page = await HongguoRepository.instance.category(page: 1, refresh: refresh);
      } else {
        page = await HongguoRepository.instance.rank(channel.rankId!, page: 1, refresh: refresh);
      }
      if (!mounted) return;
      setState(() {
        _list = page.items;
        _totalPages = page.totalPages > 0 ? page.totalPages : 1;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _list = const [];
        _error = _friendlyError(e);
      });
    }
  }

  Future<void> _goPage(int page) async {
    if (page < 1 || page > _totalPages || _loading) return;
    final channel = _Channel.all[_channel];
    setState(() {
      _loading = true;
      _error = null;
      _page = page;
    });
    try {
      final HongguoPage result;
      if (_searched) {
        result = await HongguoRepository.instance.search(_keyword, page: page);
      } else if (channel.rankId == null) {
        result = await HongguoRepository.instance.category(page: page);
      } else {
        result = await HongguoRepository.instance.rank(channel.rankId!, page: page);
      }
      if (!mounted) return;
      setState(() {
        _list = result.items;
        _totalPages = result.totalPages > 0 ? result.totalPages : _totalPages;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _list = const [];
        _error = _friendlyError(e);
      });
    }
  }

  Future<void> _search([String? word]) async {
    final query = (word ?? _controller.text).trim();
    if (query.isEmpty) {
      await _loadChannel();
      return;
    }
    if (word != null) _controller.text = word;
    setState(() {
      _loading = true;
      _searched = true;
      _keyword = query;
      _page = 1;
      _error = null;
    });
    try {
      final res = await HongguoRepository.instance.search(query, page: 1);
      if (!mounted) return;
      setState(() {
        _list = res.items;
        _totalPages = res.totalPages > 0 ? res.totalPages : 1;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _list = const [];
        _error = _friendlyError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final c = context.colors;
    final channel = _Channel.all[_channel];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageHeader(
          title: '短剧',
          subtitle: _searched ? '搜索「$_keyword」' : '红果短剧 · 官方榜单与分类',
          trailing: _DramaSearchBox(
            controller: _controller,
            focus: _focus,
            onSearch: () => _search(),
            onClear: () {
              _controller.clear();
              _loadChannel();
            },
          ),
        ),
        // 频道：去哪看
        Wrap(
          spacing: 7,
          runSpacing: 8,
          children: [
            for (var i = 0; i < _Channel.all.length; i++)
              PillTab(
                label: _Channel.all[i].label,
                active: !_searched && _channel == i,
                accentActive: true,
                onTap: () {
                  if (_channel == i && !_searched) return;
                  setState(() => _channel = i);
                  _loadChannel();
                },
              ),
          ],
        ),
        const SizedBox(height: 10),
        // 题材：搜什么
        Wrap(
          spacing: 7,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('题材', style: eyebrowStyle(c.textTertiary)),
            for (final t in _topics)
              PillTab(
                label: t,
                active: _searched && _keyword == t,
                onTap: () => _search(t),
              ),
            if (_searched)
              GestureDetector(
                onTap: () {
                  _controller.clear();
                  _loadChannel();
                },
                child: Text('清除搜索', style: uiStyle(size: 11, color: c.accent)),
              ),
          ],
        ),
        SectionHeader(
          title: _searched ? '搜索结果' : (channel.rankId == null ? '正在热播' : channel.label),
          padding: const EdgeInsets.only(top: 20, bottom: 12),
          trailing: _pager(c),
        ),
        Expanded(child: _body(c)),
      ],
    );
  }

  Widget? _pager(AppColors c) {
    if (_totalPages <= 1) {
      return _list.isEmpty ? null : Text('${_list.length} 部', style: monoStyle(size: 11, color: c.textTertiary));
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconAction(
          icon: Icons.chevron_left,
          tooltip: '上一页',
          onPressed: _page > 1 ? () => _goPage(_page - 1) : null,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text('$_page / $_totalPages', style: monoStyle(size: 11, color: c.textSecondary)),
        ),
        IconAction(
          icon: Icons.chevron_right,
          tooltip: '下一页',
          onPressed: _page < _totalPages ? () => _goPage(_page + 1) : null,
        ),
      ],
    );
  }

  Widget _body(AppColors c) {
    if (_loading) {
      return GridView.builder(
        padding: const EdgeInsets.only(bottom: 24),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 158,
          mainAxisSpacing: 20,
          crossAxisSpacing: 16,
          childAspectRatio: 0.46,
        ),
        itemCount: 12,
        itemBuilder: (_, __) => const _DramaCardSkeleton(),
      );
    }
    if (_error != null) {
      return EmptyState(
        title: '短剧没加载出来',
        description: _error,
        icon: Icons.movie_outlined,
        action: AppButton(label: '重试', onPressed: _searched ? () => _search() : () => _loadChannel(refresh: true)),
      );
    }
    if (_list.isEmpty) {
      return EmptyState(
        title: _searched ? '没找到这部剧' : '暂时没有短剧',
        description: _searched ? '换个剧名或题材再试试' : '稍后再试，或直接搜剧名',
        icon: Icons.movie_outlined,
      );
    }
    return GridView.builder(
      padding: const EdgeInsets.only(bottom: 24),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 158,
        mainAxisSpacing: 20,
        crossAxisSpacing: 16,
        childAspectRatio: 0.46,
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

class _DramaSearchBox extends StatelessWidget {
  const _DramaSearchBox({required this.controller, required this.focus, required this.onSearch, required this.onClear});

  final TextEditingController controller;
  final FocusNode focus;
  final VoidCallback onSearch;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final active = focus.hasFocus;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      height: 34,
      width: 240,
      padding: const EdgeInsets.symmetric(horizontal: 11),
      decoration: BoxDecoration(
        color: active ? c.bgCard : Colors.transparent,
        borderRadius: BorderRadius.circular(Radiuses.md),
        border: Border.all(color: active ? c.accent : c.border),
      ),
      child: Row(
        children: [
          Icon(Icons.search, size: 14, color: active ? c.accent : c.textTertiary),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: controller,
              focusNode: focus,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => onSearch(),
              style: uiStyle(size: 12, color: c.textPrimary),
              decoration: InputDecoration(
                isDense: true,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: EdgeInsets.zero,
                hintText: '搜剧名、题材或主演',
                hintStyle: uiStyle(size: 11.5, color: c.textTertiary),
              ),
            ),
          ),
          if (controller.text.isNotEmpty)
            GestureDetector(
              onTap: onClear,
              child: Icon(Icons.close, size: 13, color: c.textTertiary),
            ),
        ],
      ),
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
    final subtitle = d.cardSubtitle;

    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CoverFrame(
              hover: _hover,
              child: Stack(
                children: [
                  AspectRatio(
                    aspectRatio: 9 / 16,
                    child: CoverSheen(child: BookCover(url: d.cover, title: d.title, author: '', showTitle: false)),
                  ),
                  // 悬停时压一层暗幕 + 播放圆钮
                  AnimatedOpacity(
                    duration: const Duration(milliseconds: 150),
                    opacity: _hover ? 1 : 0,
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(Radiuses.cover),
                      ),
                      alignment: Alignment.center,
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.94), shape: BoxShape.circle),
                        child: const Icon(Icons.play_arrow_rounded, size: 23, color: Color(0xFF141413)),
                      ),
                    ),
                  ),
                  // 榜单名次角标
                  if (d.rank > 0)
                    Positioned(
                      left: 6,
                      top: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: c.accent,
                          borderRadius: BorderRadius.circular(Radiuses.xs),
                        ),
                        child: Text('${d.rank}', style: monoStyle(size: 10, color: c.onAccent, weight: FontWeight.w700)),
                      ),
                    ),
                  // 评分
                  if (d.score.isNotEmpty)
                    Positioned(
                      right: 6,
                      top: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.62),
                          borderRadius: BorderRadius.circular(Radiuses.xs),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.star_rounded, size: 10, color: Color(0xFFFFC46B)),
                            const SizedBox(width: 2),
                            Text(d.score, style: uiStyle(size: 9.5, color: Colors.white)),
                          ],
                        ),
                      ),
                    ),
                  if (d.episodeCount > 0)
                    Positioned(
                      right: 6,
                      bottom: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.62),
                          borderRadius: BorderRadius.circular(Radiuses.xs),
                        ),
                        child: Text('全 ${d.episodeCount} 集', style: uiStyle(size: 9.5, color: Colors.white)),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 9),
            Text(
              d.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: uiStyle(
                size: 12,
                height: 1.42,
                color: _hover ? c.accent : c.textPrimary,
                weight: FontWeight.w500,
              ),
            ),
            if (subtitle.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: uiStyle(size: 10.5, color: c.textTertiary)),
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
          AspectRatio(
            aspectRatio: 9 / 16,
            child: Skeleton(width: double.infinity, height: double.infinity, radius: Radiuses.cover),
          ),
          SizedBox(height: 8),
          Skeleton(width: double.infinity, height: 11, radius: 3),
          SizedBox(height: 5),
          Skeleton(width: 60, height: 9, radius: 3),
        ],
      );
}
