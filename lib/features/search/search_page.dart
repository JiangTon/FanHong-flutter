/// 搜索：书名 / 作者 / 链接或编号，支持作者筛选、热搜与历史、分页加载。
///
/// 版式照规范走：搜索框是「画布同色的内凹条 + 聚焦一圈珊瑚光」，
/// 结果行是奶油卡片、无阴影；右侧栏用一条发丝竖线跟正文分开。
library;

import 'package:flutter/material.dart';

import '../../app/navigation.dart';
import '../../data/models/book.dart';
import '../../data/repositories/discover_repository.dart';
import '../../data/repositories/search_history.dart';
import '../../data/sources/fanqie/app_api.dart';
import '../../data/sources/fanqie/web_api.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/widgets/common.dart';

/// 从搜索结果进书再退回来时，关键词和结果都还在
class _Cache {
  static String query = '';
  static List<Book> books = const [];
  static bool searched = false;
  static String? author;
}

class SearchPage extends StatefulWidget {
  const SearchPage({super.key});

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> with AutomaticKeepAliveClientMixin {
  late final TextEditingController _controller = TextEditingController(text: _Cache.query);
  final FocusNode _focus = FocusNode();

  List<Book> _books = _Cache.books;
  bool _loading = false;
  bool _searched = _Cache.searched;
  String? _error;
  String? _author;
  bool _moreLoading = false;
  bool _hasMore = false;
  int _offset = 0;

  List<String> _hot = const [];
  List<String> _history = const [];

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _author = _Cache.author;
    _focus.addListener(() => setState(() {}));
    _loadLanding();
    // 命令面板把关键词投过来时自动跑一次
    pendingSearch.addListener(_consumePending);
    WidgetsBinding.instance.addPostFrameCallback((_) => _consumePending());
  }

  @override
  void dispose() {
    pendingSearch.removeListener(_consumePending);
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _consumePending() {
    final q = pendingSearch.value.trim();
    if (q.isEmpty) return;
    pendingSearch.value = '';
    _controller.text = q;
    _search(keyword: q);
  }

  Future<void> _loadLanding() async {
    final hot = await DiscoverRepository.instance.hotWords();
    final history = await SearchHistory.load();
    if (!mounted) return;
    setState(() {
      _hot = hot;
      _history = history;
    });
  }

  /// 链接或编号直接跳详情：支持 fanqienovel.com/page/123、/reader/123、纯数字
  String? _directBookId(String input) {
    final text = input.trim();
    if (text.isEmpty) return null;
    final link = RegExp(r'(?:page|reader|book)/(\d{6,})').firstMatch(text);
    if (link != null) return link.group(1);
    if (RegExp(r'^\d{6,}$').hasMatch(text)) return text;
    return null;
  }

  Future<void> _search({String? keyword, bool append = false}) async {
    final raw = (keyword ?? _controller.text).trim();
    if (raw.isEmpty || _loading) return;
    if (!append) _controller.text = raw;

    final direct = _directBookId(raw);
    if (direct != null) {
      await openBook(direct);
      return;
    }

    setState(() {
      _loading = !append;
      _moreLoading = append;
      _searched = true;
      _error = null;
      if (!append) {
        _books = const [];
        _author = null;
        _offset = 0;
      }
    });

    var result = <Book>[];
    var more = false;
    try {
      result = await AppApi.instance.searchBooks(raw, offset: _offset, count: 20);
      more = result.length >= 20;
    } catch (_) {
      result = const [];
    }
    if (result.isEmpty && !append) {
      // App 接口不可用时退回网页搜索
      result = await WebApi.instance.search(raw);
      more = false;
    }

    if (!mounted) return;
    final seen = _books.map((e) => e.id).toSet();
    final merged = append ? [..._books, ...result.where((b) => !seen.contains(b.id))] : result;
    setState(() {
      _books = merged;
      _loading = false;
      _moreLoading = false;
      _hasMore = more && result.isNotEmpty;
      _offset = _offset + result.length;
      _error = merged.isEmpty ? '没有找到「$raw」，换个关键词或试试作者名' : null;
    });

    if (!append) {
      final history = await SearchHistory.add(raw);
      if (mounted) setState(() => _history = history);
    }
  }

  /// 作者候选：搜索结果的作者里包含关键词的那几个
  List<({String name, int count})> get _authors {
    final q = _controller.text.trim().toLowerCase();
    if (q.isEmpty) return const [];
    final map = <String, int>{};
    for (final b in _books) {
      final name = b.author.trim();
      if (name.isEmpty) continue;
      if (name.toLowerCase().contains(q) || q.contains(name.toLowerCase())) {
        map[name] = (map[name] ?? 0) + 1;
      }
    }
    final list = map.entries.map((e) => (name: e.key, count: e.value)).toList()
      ..sort((a, b) => b.count.compareTo(a.count));
    return list;
  }

  List<Book> get _visible {
    if (_author == null) return _books;
    return _books.where((b) => b.author == _author).toList();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final c = context.colors;
    final authors = _authors;
    final books = _visible;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const PageHeader(title: '搜索', subtitle: '书名、作者、fanqienovel.com 链接与书籍编号'),
        Expanded(
          child: LayoutBuilder(builder: (context, constraints) {
            final wide = constraints.maxWidth >= 900;
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _SearchBox(
                        controller: _controller,
                        focus: _focus,
                        busy: _loading,
                        onSearch: () => _search(),
                        onClear: () {
                          _controller.clear();
                          setState(() {
                            _books = const [];
                            _searched = false;
                            _error = null;
                            _author = null;
                          });
                          _focus.requestFocus();
                        },
                      ),
                      Padding(
                        padding: const EdgeInsets.only(top: 8, left: 2),
                        child: Row(
                          children: [
                            Text('Enter 搜索', style: uiStyle(size: 11, color: c.textTertiary)),
                            _dot(c),
                            Text('粘贴链接可直接打开', style: uiStyle(size: 11, color: c.textTertiary)),
                            _dot(c),
                            Text('清空后显示热搜', style: uiStyle(size: 11, color: c.textTertiary)),
                          ],
                        ),
                      ),
                      if (authors.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Row(
                            children: [
                              Text('作者', style: uiStyle(size: 11.5, color: c.textSecondary)),
                              const SizedBox(width: 8),
                              Expanded(
                                child: SizedBox(
                                  height: 27,
                                  child: ListView(
                                    scrollDirection: Axis.horizontal,
                                    children: [
                                      for (final a in authors.take(6)) ...[
                                        PillTab(
                                          label: '${a.name} · ${a.count}',
                                          active: _author == a.name,
                                          onTap: () => setState(() => _author = _author == a.name ? null : a.name),
                                        ),
                                        const SizedBox(width: 6),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 14),
                      Expanded(child: _body(books, wide)),
                    ],
                  ),
                ),
                if (wide)
                  Container(
                    width: 276,
                    margin: const EdgeInsets.only(left: 26),
                    padding: const EdgeInsets.only(left: 24),
                    decoration: BoxDecoration(border: Border(left: BorderSide(color: c.border))),
                    child: SingleChildScrollView(child: _landingPanel()),
                  ),
              ],
            );
          }),
        ),
      ],
    );
  }

  Widget _dot(AppColors c) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 7),
        child: Container(width: 2.5, height: 2.5, decoration: BoxDecoration(color: c.textTertiary, shape: BoxShape.circle)),
      );

  Widget _body(List<Book> books, bool wide) {
    final c = context.colors;
    if (_loading) {
      return ListView.separated(
        itemCount: 6,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, __) => const Skeleton(width: double.infinity, height: 112, radius: Radiuses.lg),
      );
    }

    if (!_searched) {
      if (wide) {
        return EmptyState(
          title: '搜一本书，或者直接贴链接',
          description: '支持书名、作者、fanqienovel.com 链接与书籍编号。\n也可以从右侧热搜里挑一个。',
          icon: Icons.search,
        );
      }
      return SingleChildScrollView(child: _landingPanel());
    }

    if (books.isEmpty) {
      return EmptyState(
        title: _error ?? '未找到相关书籍',
        description: '换个关键词，或直接输入作者名看看',
        icon: Icons.search_off,
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: books.length + 1,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        if (i == books.length) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Center(
              child: _hasMore && _author == null
                  ? AppButton(
                      label: _moreLoading ? '加载中…' : '加载更多',
                      busy: _moreLoading,
                      onPressed: () => _search(keyword: _controller.text, append: true),
                    )
                  : Text('— 共 ${books.length} 本 —', style: uiStyle(size: 11.5, color: c.textTertiary)),
            ),
          );
        }
        final book = books[i];
        return _ResultRow(
          book: book,
          keyword: _controller.text,
          onTap: () => openBook(book.id),
        );
      },
    );
  }

  /// 热搜 + 最近搜索（宽屏放右侧栏，窄屏放在正文）
  Widget _landingPanel() {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_hot.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text('番茄热搜', style: serifStyle(size: 14, weight: FontWeight.w600, color: c.textPrimary, letterSpacing: -0.2)),
          const SizedBox(height: 8),
          for (var i = 0; i < _hot.length && i < 10; i++)
            _HotRow(
              word: _hot[i],
              index: i + 1,
              onTap: () {
                _controller.text = _hot[i];
                _search(keyword: _hot[i]);
              },
            ),
          const SizedBox(height: 20),
        ],
        if (_history.isNotEmpty) ...[
          Row(
            children: [
              Text('最近搜索', style: serifStyle(size: 14, weight: FontWeight.w600, color: c.textPrimary, letterSpacing: -0.2)),
              const Spacer(),
              GestureDetector(
                onTap: () async {
                  await SearchHistory.clear();
                  if (mounted) setState(() => _history = const []);
                },
                child: Text('清空', style: uiStyle(size: 11, color: c.textTertiary)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 7,
            runSpacing: 8,
            children: [
              for (final h in _history)
                PillTab(
                  label: h,
                  active: false,
                  onTap: () {
                    _controller.text = h;
                    _search(keyword: h);
                  },
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// 大搜索框：奶油内凹条，聚焦时描边转珊瑚 + 一圈 3px 淡光
class _SearchBox extends StatelessWidget {
  const _SearchBox({
    required this.controller,
    required this.focus,
    required this.onSearch,
    required this.onClear,
    required this.busy,
  });

  final TextEditingController controller;
  final FocusNode focus;
  final VoidCallback onSearch;
  final VoidCallback onClear;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final active = focus.hasFocus;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      height: 50,
      padding: const EdgeInsets.only(left: 15, right: 7),
      decoration: BoxDecoration(
        color: active ? c.bgPrimary : c.bgCard,
        borderRadius: BorderRadius.circular(Radiuses.lg),
        border: Border.all(color: active ? c.accent : c.border),
        boxShadow: active
            ? [BoxShadow(color: c.accent.withValues(alpha: 0.15), blurRadius: 0, spreadRadius: 3)]
            : null,
      ),
      child: Row(
        children: [
          Icon(Icons.search, size: 18, color: active ? c.accent : c.textTertiary),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: controller,
              focusNode: focus,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => onSearch(),
              cursorColor: c.accent,
              style: uiStyle(size: 14.5, color: c.textPrimary),
              decoration: InputDecoration(
                isDense: true,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: EdgeInsets.zero,
                hintText: '搜书名、作者，或粘贴 fanqienovel.com 链接',
                hintStyle: uiStyle(size: 13, color: c.textTertiary),
              ),
            ),
          ),
          if (controller.text.isNotEmpty)
            GestureDetector(
              onTap: onClear,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Icon(Icons.close, size: 15, color: c.textTertiary),
              ),
            ),
          const SizedBox(width: 4),
          if (busy)
            const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
          else
            AppButton(label: '搜索', kind: AppButtonKind.primary, dense: true, onPressed: onSearch),
        ],
      ),
    );
  }
}

class _HotRow extends StatefulWidget {
  const _HotRow({required this.word, required this.index, required this.onTap});

  final String word;
  final int index;
  final VoidCallback onTap;

  @override
  State<_HotRow> createState() => _HotRowState();
}

class _HotRowState extends State<_HotRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final hot = widget.index <= 3;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          decoration: BoxDecoration(color: _hover ? c.hover : Colors.transparent, borderRadius: BorderRadius.circular(Radiuses.sm)),
          child: Row(
            children: [
              SizedBox(
                width: 16,
                child: Text(
                  '${widget.index}',
                  textAlign: TextAlign.center,
                  style: monoStyle(size: 11, weight: hot ? FontWeight.w700 : FontWeight.w500, color: hot ? c.accent : c.textTertiary),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.word,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: uiStyle(size: 12.5, color: _hover ? c.textPrimary : c.textSecondary),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 搜索结果行：封面 + 书名 + 两行简介 + 元信息
class _ResultRow extends StatefulWidget {
  const _ResultRow({required this.book, required this.onTap, this.keyword = ''});

  final Book book;
  final VoidCallback onTap;
  final String keyword;

  @override
  State<_ResultRow> createState() => _ResultRowState();
}

class _ResultRowState extends State<_ResultRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final b = widget.book;
    final desc = b.description.replaceAll(RegExp(r'\s+'), ' ').trim();
    final meta = [
      if (b.author.isNotEmpty) b.author,
      if (b.category.isNotEmpty) b.category,
      if (b.wordCount > 0) '${(b.wordCount / 10000).round()} 万字',
      if (b.status.isNotEmpty) b.status,
    ].join(' · ');

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 130),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: _hover ? c.bgCardAlt : c.bgCard,
            borderRadius: BorderRadius.circular(Radiuses.lg),
            border: Border.all(color: _hover ? c.borderStrong : c.border),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 62,
                height: 89,
                child: CoverFrame(child: BookCover(url: b.cover, title: b.title, author: b.author, showTitle: false)),
              ),
              const SizedBox(width: 15),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      b.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: serifStyle(size: 15, weight: FontWeight.w600, color: c.textPrimary, letterSpacing: -0.2),
                    ),
                    const SizedBox(height: 5),
                    Text(meta, maxLines: 1, overflow: TextOverflow.ellipsis, style: uiStyle(size: 11, color: c.textTertiary)),
                    if (desc.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        desc,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: uiStyle(size: 11.5, color: c.textSecondary, height: 1.75),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Icon(Icons.chevron_right, size: 16, color: _hover ? c.accent : c.textTertiary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
