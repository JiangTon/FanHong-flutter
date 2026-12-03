/// 发现：榜单 + 二级分类，以及按分类浏览。
library;

import 'package:flutter/material.dart';

import '../../app/navigation.dart';
import '../../data/models/book.dart';
import '../../data/repositories/discover_repository.dart';
import '../../data/sources/fanqie/web_api.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/widgets/common.dart';

/// 「分类」tab 用一个特殊 id，和榜单区分开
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
      if (_board == _categoryTab || !_currentBoard.hasCategory) _category = null;
    });
    _load();
  }

  void _selectCategory(CategoryDef? category) {
    if (_category?.id == category?.id && _category?.gender == category?.gender) return;
    setState(() => _category = category);
    _load();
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
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text('发现好书', style: serifStyle(size: 27, weight: FontWeight.w600, color: c.textPrimary)),
            const SizedBox(width: 12),
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                isCategoryTab ? '按分类找书' : _currentBoard.desc,
                style: TextStyle(fontSize: 12.5, color: c.textSecondary),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 36,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final b in rankBoards)
                Padding(
                  padding: const EdgeInsets.only(right: 26),
                  child: UnderlineTab(label: b.name, active: _board == b.id, onTap: () => _selectBoard(b.id)),
                ),
              UnderlineTab(
                label: '分类',
                active: isCategoryTab,
                onTap: () {
                  if (isCategoryTab) return;
                  setState(() => _board = _categoryTab);
                },
              ),
            ],
          ),
        ),
        Container(height: 1, color: c.border),
        if (!isCategoryTab && _currentBoard.hasCategory) ...[
          const SizedBox(height: 12),
          _CategoryChips(selected: _category, onSelect: _selectCategory),
        ],
        const SizedBox(height: 14),
        Expanded(
          child: isCategoryTab
              ? const _CategoryBrowser()
              : books == null
                  ? (loading
                      ? const BookGridSkeleton(count: 12)
                      : EmptyState(
                          title: error ?? '加载失败',
                          action: AppButton(label: '重试', onPressed: () => _load(force: true)),
                        ))
                  : books.isEmpty
                      ? EmptyState(
                          title: error ?? '这个榜单暂时没有数据',
                          description: _board == 'finish' && _category != null
                              ? '完本榜按分类过滤后这一页没有完结作品，可以点「加载更多」或换个分类'
                              : null,
                          action: AppButton(label: '重试', onPressed: () => _load(force: true)),
                        )
                      : _BookGrid(
                          books: books,
                          onTap: (b) => openBook(b.id),
                          onLoadMore: _hasMore[_key] == true ? _loadMore : null,
                          loadingMore: _moreLoading.contains(_key),
                        ),
        ),
      ],
    );
  }
}

/// 二级分类：先选「全部 / 男频 / 女频」，再在该性别下选具体分类。
///
/// 一个性别有近 20 个分类，横向一行放不下（要拖着找），这里用 Wrap 铺成多行，
/// 一屏就能看全，点哪个都在视线里。
class _CategoryChips extends StatelessWidget {
  const _CategoryChips({required this.selected, required this.onSelect});

  final CategoryDef? selected;
  final ValueChanged<CategoryDef?> onSelect;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final all = allCategories();
    final male = all.where((e) => e.male).toList();
    final female = all.where((e) => !e.male).toList();
    final gender = selected?.gender;
    final visible = gender == null ? const <CategoryDef>[] : (gender == '1' ? male : female);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            PillTab(label: '全部', active: selected == null, onTap: () => onSelect(null)),
            PillTab(
              label: '男频',
              active: gender == '1',
              onTap: () => onSelect(gender == '1' ? null : male.first),
            ),
            PillTab(
              label: '女频',
              active: gender == '0',
              onTap: () => onSelect(gender == '0' ? null : female.first),
            ),
          ],
        ),
        if (visible.isNotEmpty) ...[
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '分类',
                  style: TextStyle(fontSize: 11.5, color: c.textSecondary),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 8,
                  children: [
                    for (final cat in visible)
                      PillTab(
                        label: cat.name,
                        active: selected?.id == cat.id && selected?.gender == cat.gender,
                        onTap: () => onSelect(cat),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _BookGrid extends StatelessWidget {
  const _BookGrid({required this.books, required this.onTap, this.onLoadMore, this.loadingMore = false});

  final List<Book> books;
  final ValueChanged<Book> onTap;
  final VoidCallback? onLoadMore;
  final bool loadingMore;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return LayoutBuilder(builder: (context, constraints) {
      final columns = (constraints.maxWidth / 170).floor().clamp(2, 10);
      return CustomScrollView(
        slivers: [
          SliverGrid(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              crossAxisSpacing: 20,
              mainAxisSpacing: 26,
              childAspectRatio: 0.52,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, i) => RankBookCard(book: books[i], no: i + 1, onTap: () => onTap(books[i])),
              childCount: books.length,
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 22),
              child: Center(
                child: onLoadMore == null
                    ? Text('— 到底了 —', style: TextStyle(fontSize: 12, color: c.textSecondary))
                    : AppButton(label: loadingMore ? '加载中…' : '加载更多', busy: loadingMore, onPressed: onLoadMore),
              ),
            ),
          ),
        ],
      );
    });
  }
}

// ------------------------------------------------------------------ 分类浏览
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 性别 + 榜单维度
        Row(
          children: [
            for (final g in const [('1', '男频'), ('0', '女频')]) ...[
              PillTab(
                label: g.$2,
                active: _gender == g.$1,
                onTap: () {
                  if (_gender == g.$1) return;
                  setState(() {
                    _gender = g.$1;
                    _category = _visible.first;
                  });
                  _reset();
                },
              ),
              const SizedBox(width: 8),
            ],
            const SizedBox(width: 6),
            for (final m in const [('2', '阅读榜'), ('1', '新书榜')]) ...[
              PillTab(
                label: m.$2,
                active: _mold == m.$1,
                onTap: () {
                  if (_mold == m.$1) return;
                  setState(() => _mold = m.$1);
                  _reset();
                },
              ),
              const SizedBox(width: 8),
            ],
          ],
        ),
        const SizedBox(height: 10),
        // 分类：铺满换行，一屏看全
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('分类', style: TextStyle(fontSize: 11.5, color: c.textSecondary)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Wrap(
                spacing: 6,
                runSpacing: 8,
                children: [
                  for (final cat in _visible)
                    PillTab(
                      label: cat.name,
                      active: _category.id == cat.id && _category.gender == cat.gender,
                      onTap: () {
                        if (_category.id == cat.id) return;
                        setState(() => _category = cat);
                        _reset();
                      },
                    ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        // 完结状态 + 排序
        Row(
          children: [
            for (final f in const [(null, '全部'), (true, '已完结'), (false, '连载中')]) ...[
              PillTab(
                label: f.$2,
                active: _finishedOnly == f.$1,
                onTap: () => setState(() => _finishedOnly = f.$1),
              ),
              const SizedBox(width: 6),
            ],
            const SizedBox(width: 10),
            Text('排序', style: TextStyle(fontSize: 11.5, color: c.textSecondary)),
            const SizedBox(width: 8),
            for (final s in const [(_LibSort.rank, '榜单'), (_LibSort.words, '字数')]) ...[
              PillTab(
                label: s.$2,
                active: _sort == s.$1,
                onTap: () => setState(() => _sort = s.$1),
              ),
              const SizedBox(width: 6),
            ],
            const Spacer(),
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Text(
                '已加载 ${_raw.length} 本',
                style: TextStyle(fontSize: 10.5, color: c.textSecondary.withValues(alpha: 0.8)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Expanded(
          child: _loading
              ? const BookGridSkeleton(count: 12)
              : shown.isEmpty
                  ? EmptyState(
                      title: '这个筛选没有作品',
                      description: _finishedOnly == null
                          ? '换个分类或榜单看看'
                          : '该分类符合条件的作品还没加载到，点「加载更多」翻一翻，或换个筛选',
                      action: AppButton(label: '重试', onPressed: _reset),
                    )
                  : _BookGrid(
                      books: shown,
                      onTap: (b) => openBook(b.id),
                      onLoadMore: _hasMore ? () => _load(_page + 1) : null,
                      loadingMore: _moreLoading,
                    ),
        ),
      ],
    );
  }
}
