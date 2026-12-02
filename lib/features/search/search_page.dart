/// 搜索：书名 / 作者 / 链接或编号，支持作者筛选、热搜与历史、分页加载。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
    _loadLanding();
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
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
        Text('搜索', style: serifStyle(size: 27, weight: FontWeight.w600, color: c.textPrimary)),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 44,
                child: TextField(
                  controller: _controller,
                  focusNode: _focus,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _search(),
                  onChanged: (_) => setState(() {}),
                  style: TextStyle(fontSize: 14, color: c.textPrimary),
                  decoration: InputDecoration(
                    hintText: '书名、作者、链接或编号',
                    prefixIcon: const Icon(Icons.search, size: 18),
                    suffixIcon: _controller.text.isEmpty
                        ? null
                        : GestureDetector(
                            onTap: () {
                              _controller.clear();
                              setState(() {
                                _books = const [];
                                _searched = false;
                                _error = null;
                                _author = null;
                              });
                              _focus.requestFocus();
                            },
                            child: Icon(Icons.close, size: 16, color: c.textSecondary),
                          ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            AppButton(label: '搜索', kind: AppButtonKind.primary, busy: _loading, onPressed: () => _search()),
          ],
        ),
        const SizedBox(height: 14),
        // 作者候选
        if (authors.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              children: [
                Text('作者', style: TextStyle(fontSize: 11.5, color: c.textSecondary)),
                const SizedBox(width: 8),
                Expanded(
                  child: SizedBox(
                    height: 26,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        for (final a in authors.take(6)) ...[
                          PillTab(
                            label: '${a.name} · ${a.count} 本',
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
        Expanded(child: _body(books, authors)),
      ],
    );
  }

  Widget _body(List<Book> books, List<({String name, int count})> authors) {
    final c = context.colors;
    if (_loading) return const BookGridSkeleton(count: 8);

    if (!_searched) {
      return SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_hot.isNotEmpty) ...[
              _sectionTitle('番茄热搜', c),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var i = 0; i < _hot.length; i++)
                    _WordChip(
                      word: _hot[i],
                      index: i + 1,
                      onTap: () {
                        _controller.text = _hot[i];
                        _search(keyword: _hot[i]);
                      },
                    ),
                ],
              ),
              const SizedBox(height: 24),
            ],
            if (_history.isNotEmpty) ...[
              Row(
                children: [
                  _sectionTitle('搜索历史', c),
                  const Spacer(),
                  AppButton(
                    label: '清空',
                    kind: AppButtonKind.ghost,
                    dense: true,
                    onPressed: () async {
                      await SearchHistory.clear();
                      if (mounted) setState(() => _history = const []);
                    },
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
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
              const SizedBox(height: 20),
            ],
            if (_hot.isEmpty && _history.isEmpty)
              EmptyState(
                title: '搜一本书，或者直接贴链接',
                description: '支持书名、作者、fanqienovel.com 链接与书籍编号；\n首页「搜索」会优先用 App 接口，失败自动回退网页搜索',
              ),
          ],
        ),
      );
    }

    if (books.isEmpty) {
      return EmptyState(
        title: _error ?? '未找到相关书籍',
        description: '换个关键词，或直接输入作者名看看',
      );
    }

    return LayoutBuilder(builder: (context, constraints) {
      final columns = (constraints.maxWidth / 160).floor().clamp(2, 12);
      return CustomScrollView(
        slivers: [
          SliverGrid(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              crossAxisSpacing: 20,
              mainAxisSpacing: 22,
              childAspectRatio: 0.52,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, i) {
                final book = books[i];
                return BookCard(
                  book: book,
                  onTap: () => openBook(book.id),
                  subtitle: book.author,
                );
              },
              childCount: books.length,
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 22),
              child: Center(
                child: _hasMore && _author == null
                    ? AppButton(
                        label: _moreLoading ? '加载中…' : '加载更多',
                        busy: _moreLoading,
                        onPressed: () => _search(keyword: _controller.text, append: true),
                      )
                    : Text('— 共 ${books.length} 本 —', style: TextStyle(fontSize: 12, color: c.textSecondary)),
              ),
            ),
          ),
        ],
      );
    });
  }

  Widget _sectionTitle(String text, AppColors c) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(text, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: c.textPrimary)),
      );
}

class _WordChip extends StatelessWidget {
  const _WordChip({required this.word, required this.index, required this.onTap});

  final String word;
  final int index;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final hot = index <= 3;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 280),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: c.bgSecondary,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: c.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('$index', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: hot ? c.accent : c.textSecondary)),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                word,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: c.textPrimary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
