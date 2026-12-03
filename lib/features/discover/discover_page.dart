/// 发现：编辑推荐首屏 + 榜单 + 二级分类。
library;

import 'package:flutter/material.dart';

import '../../app/navigation.dart';
import '../../data/models/book.dart';
import '../../data/repositories/catalog_repository.dart';
import '../../data/repositories/discover_repository.dart';
import '../../data/sources/fanqie/web_api.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/widgets/common.dart';

/// 「分类」用一个特殊 id，和四个榜单区分开
const String _categoryTab = '__category__';

class DiscoverPage extends StatefulWidget {
  const DiscoverPage({super.key});

  @override
  State<DiscoverPage> createState() => _DiscoverPageState();
}

class _DiscoverPageState extends State<DiscoverPage> with AutomaticKeepAliveClientMixin {
  String _board = 'recommend';
  CategoryDef? _category;

  final Map<String, List<Book>> _books = {};
  final Map<String, bool> _hasMore = {};

  /// 已加载到源数据的第几页（完本榜过滤后条数会变少，不能按 books.length 推算）
  final Map<String, int> _sourcePage = {};
  final Set<String> _loading = {};
  final Set<String> _moreLoading = {};
  final Map<String, String> _error = {};

  /// 首屏推荐的封面，第一次加载成功后就固定，翻榜单时不跳
  Book? _featured;
  Book? _featuredNext;
  bool _opening = false;

  @override
  bool get wantKeepAlive => true;

  String get _key => '$_board|${_category?.id ?? 'all'}';

  RankBoard get _currentBoard => rankBoards.firstWhere(
        (b) => b.id == _board,
        orElse: () => rankBoards.first,
      );

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool force = false}) async {
    final key = _key;
    if (!force && _books.containsKey(key)) return;
    if (_loading.contains(key)) return;
    setState(() {
      _loading.add(key);
      _error.remove(key);
    });
    try {
      final res = await DiscoverRepository.instance.load(boardId: _board, category: _category);
      if (!mounted) return;
      setState(() {
        _books[key] = res.books;
        _hasMore[key] = res.hasMore;
        _sourcePage[key] = 0;
        _loading.remove(key);
        if (res.books.isEmpty) _error[key] = '这个榜单暂时没有数据，换个分类试试';
        if (res.books.length >= 1) {
          _featured ??= res.books.first;
          _featuredNext ??= res.books.length > 1 ? res.books[1] : res.books.first;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading.remove(key);
        _error[key] = '$e'.replaceFirst('HttpError: ', '');
      });
    }
  }

  Future<void> _loadMore() async {
    final key = _key;
    if (_moreLoading.contains(key) || _hasMore[key] != true) return;
    setState(() => _moreLoading.add(key));
    try {
      final page = (_sourcePage[key] ?? 0) + 1;
      final res = await DiscoverRepository.instance.load(boardId: _board, category: _category, page: page);
      if (!mounted) return;
      setState(() {
        final seen = (_books[key] ?? const <Book>[]).map((e) => e.id).toSet();
        _books[key] = [...?_books[key], ...res.books.where((b) => !seen.contains(b.id))];
        _hasMore[key] = res.hasMore;
        _sourcePage[key] = page;
      });
    } catch (_) {
      // 加载更多失败保持原列表，用户可以再点一次
    } finally {
      _moreLoading.remove(key);
      if (mounted) setState(() {});
    }
  }

  void _selectBoard(String id) {
    if (_board == id) return;
    setState(() {
      _board = id;
      if (!_currentBoard.hasCategory) _category = null;
    });
    _load();
  }

  void _selectGender(String? gender) {
    if (gender == null) {
      if (_category == null) return;
      setState(() => _category = null);
      _load();
      return;
    }
    if (_category?.gender == gender) return;
    final first = allCategories().firstWhere((e) => e.gender == gender);
    setState(() => _category = first);
    _load();
  }

  void _selectCategory(CategoryDef cat) {
    if (_category?.id == cat.id && _category?.gender == cat.gender) return;
    setState(() => _category = cat);
    _load();
  }

  /// 首屏「开始阅读」：先拿目录，再从第一章进阅读器
  Future<void> _readFeatured() async {
    final book = _featured;
    if (book == null || _opening) return;
    setState(() => _opening = true);
    try {
      final entry = await CatalogRepository.instance.load(book.id);
      if (entry.chapters.isEmpty) throw '这本书还没有可读章节';
      await openReader(book.id, entry.chapters.first.id);
    } catch (e) {
      if (mounted) showToast(context, '$e'.replaceFirst('HttpError: ', ''), error: true);
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final c = context.colors;
    final books = _books[_key];
    final loading = _loading.contains(_key);
    final error = _error[_key];
    final isCategoryTab = _board == _categoryTab;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageHeader(
          title: '发现',
          subtitle: isCategoryTab
              ? '按分类找书 · 男女频 × 阅读榜 / 新书榜'
              : loading && books == null
                  ? '正在挑今天的好故事…'
                  : '${_currentBoard.name} · ${_category?.name ?? '全部'} · 共 ${books?.length ?? 0} 本',
          trailing: _SearchHint(onTap: () => shellTab.value = 1),
        ),
        if (isCategoryTab)
          const Expanded(child: _CategoryBrowser())
        else
          Expanded(
          child: CustomScrollView(
            slivers: [
              if (_featured != null)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: DiscoverHero(
                      book: _featured!,
                      next: _featuredNext,
                      busy: _opening,
                      onRead: _readFeatured,
                      onOpen: () => openBook(_featured!.id),
                    ),
                  ),
                ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 20, bottom: 12),
                  child: Row(
                    children: [
                      Text('榜单', style: serifStyle(size: 17, weight: FontWeight.w600, color: c.textPrimary, letterSpacing: 0.3)),
                      const SizedBox(width: 14),
                      SegControl(
                        options: [for (final b in rankBoards) b.name, '分类'],
                        index: isCategoryTab
                            ? rankBoards.length
                            : rankBoards.indexWhere((b) => b.id == _board).clamp(0, rankBoards.length - 1),
                        onChanged: (i) {
                          if (i == rankBoards.length) {
                            if (!isCategoryTab) setState(() => _board = _categoryTab);
                            return;
                          }
                          _selectBoard(rankBoards[i].id);
                        },
                      ),
                      const Spacer(),
                      SegControl(
                        options: const ['全部', '男频', '女频'],
                        index: _category == null ? 0 : (_category!.male ? 1 : 2),
                        onChanged: (i) => _selectGender(i == 0 ? null : (i == 1 ? '1' : '0')),
                      ),
                    ],
                  ),
                ),
              ),
              if (_currentBoard.hasCategory && _category != null)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Wrap(
                      spacing: 7,
                      runSpacing: 8,
                      children: [
                        for (final cat in allCategories().where((e) => e.gender == _category!.gender))
                          PillTab(
                            label: cat.name,
                            active: _category!.id == cat.id,
                            onTap: () => _selectCategory(cat),
                          ),
                      ],
                    ),
                  ),
                ),
              if (books == null && loading)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: BookGridSkeleton(count: 12),
                  ),
                )
              else if (books == null)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: EmptyState(
                    title: error ?? '加载失败',
                    action: AppButton(label: '重试', onPressed: () => _load(force: true)),
                  ),
                )
              else if (books.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: EmptyState(
                    title: error ?? '这个榜单暂时没有数据',
                    description: _board == 'finish' && _category != null
                        ? '完本榜按分类过滤后这一页没有完结作品，可以点「加载更多」或换个分类'
                        : null,
                    action: AppButton(label: '重试', onPressed: () => _load(force: true)),
                  ),
                )
              else ...[
                SliverPadding(
                  padding: const EdgeInsets.only(top: 2),
                  sliver: _BookGrid(
                    books: books,
                    onTap: (b) => openBook(b.id),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 22),
                    child: Center(
                      child: _hasMore[_key] == true
                          ? AppButton(
                              label: _moreLoading.contains(_key) ? '加载中…' : '加载更多',
                              busy: _moreLoading.contains(_key),
                              onPressed: _loadMore,
                            )
                          : Text('— 到底了 —', style: uiStyle(size: 11.5, color: c.textTertiary)),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// 顶部假装成输入框的搜索入口，点一下跳到搜索页
class _SearchHint extends StatefulWidget {
  const _SearchHint({required this.onTap});

  final VoidCallback onTap;

  @override
  State<_SearchHint> createState() => _SearchHintState();
}

class _SearchHintState extends State<_SearchHint> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          height: 34,
          width: 286,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: c.bgCard,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _hover ? c.borderStrong : c.border),
            boxShadow: c.shadowSm,
          ),
          child: Row(
            children: [
              Icon(Icons.search, size: 15, color: c.textTertiary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '搜书名、作者，或粘贴链接',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: uiStyle(size: 11.5, color: c.textTertiary),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: c.bgCardAlt,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: c.border),
                ),
                child: Text('Ctrl K', style: monoStyle(size: 9.5, color: c.textTertiary)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 首屏推荐：左边文案 + 右边两本斜放的封面。
/// 公开是为了让布局测试能单独渲染它（真实数据要联网，测试里拿不到）。
class DiscoverHero extends StatefulWidget {
  const DiscoverHero({super.key, required this.book, required this.next, required this.onRead, required this.onOpen, this.busy = false});

  final Book book;
  final Book? next;
  final VoidCallback onRead;
  final VoidCallback onOpen;
  final bool busy;

  @override
  State<DiscoverHero> createState() => _DiscoverHeroState();
}

class _DiscoverHeroState extends State<DiscoverHero> {
  bool _hoverArt = false;

  String get _meta {
    final b = widget.book;
    final parts = <String>[];
    if (b.wordCount > 0) parts.add('${(b.wordCount / 10000).round()} 万字');
    if (b.status.isNotEmpty) parts.add(b.status);
    if (b.category.isNotEmpty) parts.add(b.category);
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final book = widget.book;
    final desc = book.description.replaceAll(RegExp(r'\s+'), ' ').trim();
    return LayoutBuilder(builder: (context, constraints) {
      final wide = constraints.maxWidth > 720;
      return Container(
        height: 212,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(Radiuses.lg),
          border: Border.all(color: c.border),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: c.isDark
                ? const [Color(0xFF2A2622), Color(0xFF24211D), Color(0xFF2C2723)]
                : const [Color(0xFFEFE7DA), Color(0xFFF7F2E8), Color(0xFFEDE4D6)],
          ),
        ),
        child: Stack(
          children: [
            // 右上角暖光
            Positioned(
              right: -40,
              top: -80,
              child: Container(
                width: 420,
                height: 320,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(colors: [c.accent.withValues(alpha: c.isDark ? 0.24 : 0.20), c.accent.withValues(alpha: 0)]),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(30, 20, wide ? 24 : 30, 18),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Row(
                          children: [
                            Container(width: 14, height: 1, color: c.accent),
                            const SizedBox(width: 6),
                            Text('今日编辑推荐', style: eyebrowStyle(c.accent)),
                          ],
                        ),
                        const SizedBox(height: 7),
                        Text(
                          book.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: serifStyle(size: 28, weight: FontWeight.w600, color: c.textPrimary, letterSpacing: 1),
                        ),
                        const SizedBox(height: 5),
                        if (desc.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Text(
                              desc,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: uiStyle(size: 12, color: c.textSecondary, height: 1.75),
                            ),
                          )
                        else
                          const SizedBox(height: 8),
                        Row(
                          children: [
                            AppButton(label: '开始阅读', kind: AppButtonKind.primary, busy: widget.busy, onPressed: widget.onRead),
                            const SizedBox(width: 10),
                            AppButton(label: '查看详情', onPressed: widget.onOpen),
                            if (_meta.isNotEmpty) ...[
                              const SizedBox(width: 12),
                              Flexible(
                                child: Text(
                                  _meta,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: uiStyle(size: 11, color: c.textTertiary),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (wide) ...[
                    const SizedBox(width: 20),
                    MouseRegion(
                      cursor: SystemMouseCursors.click,
                      onEnter: (_) => setState(() => _hoverArt = true),
                      onExit: (_) => setState(() => _hoverArt = false),
                      child: GestureDetector(
                        onTap: widget.onOpen,
                        child: SizedBox(
                          width: 196,
                          height: 156,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              if (widget.next != null)
                                Positioned(
                                  right: 2,
                                  top: 20,
                                  child: Transform.rotate(
                                    angle: 0.10,
                                    child: _heroCover(widget.next!, 86, 128, 0.92),
                                  ),
                                ),
                              Positioned(
                                right: 44,
                                top: 4,
                                child: AnimatedRotation(
                                  duration: const Duration(milliseconds: 200),
                                  turns: _hoverArt ? 0 : -0.011,
                                  child: _heroCover(book, 96, 144, 1),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      );
    });
  }

  Widget _heroCover(Book b, double w, double h, double opacity) {
    final c = context.colors;
    return Opacity(
      opacity: opacity,
      child: Container(
        width: w,
        height: h,
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), boxShadow: c.shadowMd),
        child: CoverSheen(child: BookCover(url: b.cover, title: b.title, author: b.author)),
      ),
    );
  }
}

class _BookGrid extends StatelessWidget {
  const _BookGrid({required this.books, required this.onTap});

  final List<Book> books;
  final ValueChanged<Book> onTap;

  @override
  Widget build(BuildContext context) {
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.crossAxisExtent;
        final columns = (width / 150).floor().clamp(2, 10);
        return SliverGrid(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: 18,
            mainAxisSpacing: 22,
            childAspectRatio: 0.48,
          ),
          delegate: SliverChildBuilderDelegate(
            (context, i) => RankBookCard(book: books[i], no: i + 1, onTap: () => onTap(books[i])),
            childCount: books.length,
          ),
        );
      },
    );
  }
}

// ------------------------------------------------------------------ 分类书库
/// 分类书库：性别 / 分类 / 阅读榜·新书榜 / 完结状态 / 排序 都不跳页。
///
/// 数据源是番茄网页的分类排行（每页 30 本、单分类共约 100 本）。
/// 接口本身不支持「完结」「按字数/人气排序」，这些在客户端做——
/// 所以一次取两页攒出池子，筛选后不至于只剩两三本。
enum _LibSort { rank, words }

class _CategoryBrowser extends StatefulWidget {
  const _CategoryBrowser();

  @override
  State<_CategoryBrowser> createState() => _CategoryBrowserState();
}

class _CategoryBrowserState extends State<_CategoryBrowser> with AutomaticKeepAliveClientMixin {
  final List<CategoryDef> _all = allCategories();
  String _gender = '1';
  String _mold = '2';
  late CategoryDef _category = _all.firstWhere((e) => e.male);

  /// 已加载的原始列表（筛选前）
  List<Book> _raw = const [];
  bool _hasMore = false;
  bool _loading = true;
  bool _moreLoading = false;
  int _page = 0;
  int _generation = 0;

  /// null = 不限
  bool? _finishedOnly;
  _LibSort _sort = _LibSort.rank;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load(0);
  }

  List<CategoryDef> get _visible => _all.where((e) => e.gender == _gender).toList();

  List<Book> get _shown {
    var list = _raw;
    if (_finishedOnly != null) {
      list = list.where((b) => b.finished == _finishedOnly).toList();
    }
    if (_sort == _LibSort.words) {
      list = [...list]..sort((a, b) => b.wordCount.compareTo(a.wordCount));
    }
    return list;
  }

  Future<void> _load(int page) async {
    final gen = ++_generation;
    setState(() {
      _loading = page == 0;
      _moreLoading = page > 0;
    });

    // 每次取两页：接口 30 本/页，攒到 60 本再做筛选与排序
    final rankId = '${_category.gender}_${_mold}_${_category.id}';
    final results = await Future.wait([
      WebApi.instance.categoryRanking(rankId, page * 2),
      WebApi.instance.categoryRanking(rankId, page * 2 + 1),
    ]);
    if (!mounted || gen != _generation) return;

    final seen = page == 0 ? <String>{} : _raw.map((e) => e.id).toSet();
    final fresh = <Book>[];
    var hasMore = false;
    for (final res in results) {
      for (final book in res.books) {
        if (seen.add(book.id)) fresh.add(book);
      }
      hasMore = res.hasMore;
    }

    setState(() {
      _raw = page == 0 ? fresh : [..._raw, ...fresh];
      _hasMore = hasMore;
      _loading = false;
      _moreLoading = false;
      _page = page;
    });
  }

  void _reset() {
    _raw = const [];
    _load(0);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final c = context.colors;
    final shown = _shown;

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SegControl(
                    options: const ['男频', '女频'],
                    index: _gender == '1' ? 0 : 1,
                    onChanged: (i) {
                      final g = i == 0 ? '1' : '0';
                      if (_gender == g) return;
                      setState(() {
                        _gender = g;
                        _category = _visible.first;
                      });
                      _reset();
                    },
                  ),
                  SegControl(
                    options: const ['阅读榜', '新书榜'],
                    index: _mold == '2' ? 0 : 1,
                    dense: true,
                    onChanged: (i) {
                      final m = i == 0 ? '2' : '1';
                      if (_mold == m) return;
                      setState(() => _mold = m);
                      _reset();
                    },
                  ),
                  SegControl(
                    options: const ['全部', '已完结', '连载中'],
                    index: _finishedOnly == null ? 0 : (_finishedOnly! ? 1 : 2),
                    dense: true,
                    onChanged: (i) => setState(() => _finishedOnly = i == 0 ? null : i == 1),
                  ),
                  SegControl(
                    options: const ['榜单序', '字数'],
                    index: _sort == _LibSort.rank ? 0 : 1,
                    dense: true,
                    onChanged: (i) => setState(() => _sort = i == 0 ? _LibSort.rank : _LibSort.words),
                  ),
                  Text('已加载 ${_raw.length} 本', style: uiStyle(size: 10.5, color: c.textTertiary)),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 7,
                runSpacing: 8,
                children: [
                  for (final cat in _visible)
                    PillTab(
                      label: cat.name,
                      active: _category.id == cat.id,
                      onTap: () {
                        if (_category.id == cat.id) return;
                        setState(() => _category = cat);
                        _reset();
                      },
                    ),
                ],
              ),
              const SizedBox(height: 14),
            ],
          ),
        ),
        if (_loading)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.only(top: 8),
              child: BookGridSkeleton(count: 12),
            ),
          )
        else if (shown.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: EmptyState(
              title: '这个筛选没有作品',
              description: _finishedOnly == null ? '换个分类或榜单看看' : '该分类符合条件的作品还没加载到，点「加载更多」翻一翻，或换个筛选',
              action: AppButton(label: '重试', onPressed: _reset),
            ),
          )
        else ...[
          _BookGrid(books: shown, onTap: (b) => openBook(b.id)),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 22),
              child: Center(
                child: _hasMore
                    ? AppButton(label: _moreLoading ? '加载中…' : '加载更多', busy: _moreLoading, onPressed: () => _load(_page + 1))
                    : Text('— 到底了 —', style: uiStyle(size: 11.5, color: c.textTertiary)),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
