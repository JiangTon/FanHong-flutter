/// 命令面板（Ctrl/⌘ + K）：一处完成「跳页面、找书、搜番茄」。
///
/// 设计上照 Claude 规范走：整块浮层用奶油画布 + 大圆角 + 一层实投影；
/// 分组标题用小标签；选中行只换奶油重色块，不用珊瑚大面积铺色。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/navigation.dart';
import '../../data/models/book.dart';
import '../../data/repositories/bookshelf_repository.dart';
import '../../data/repositories/local_library.dart';
import '../../data/repositories/offline_repository.dart';
import '../../data/repositories/settings_repository.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/theme/tokens.dart';
import '../about/about_dialog.dart';
import '../settings/settings_sheet.dart';

Future<void> showCommandPalette(BuildContext context) async {
  await showDialog<void>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.32),
    builder: (_) => const CommandPalette(),
  );
}

/// 一条可执行的结果
class _Entry {
  const _Entry({
    required this.label,
    required this.group,
    required this.icon,
    required this.onRun,
    this.hint = '',
    this.keywords = const [],
  });

  final String label;
  final String group;
  final IconData icon;
  final String hint;
  final List<String> keywords;
  final VoidCallback onRun;
}

class CommandPalette extends StatefulWidget {
  const CommandPalette({super.key});

  @override
  State<CommandPalette> createState() => _CommandPaletteState();
}

class _CommandPaletteState extends State<CommandPalette> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focus = FocusNode();
  final ScrollController _scroll = ScrollController();

  /// 页面与动作
  late final List<_Entry> _pages = [
    _nav('发现', '榜单与分类', Icons.explore_outlined, ShellTabs.discover),
    _nav('短剧', '红果短剧频道', Icons.movie_outlined, ShellTabs.drama),
    _nav('搜索', '按书名、作者或链接搜索', Icons.search, ShellTabs.search),
    _nav('书架', '在读、历史与离线', Icons.menu_book_outlined, ShellTabs.bookshelf),
    _nav('下载', '离线下载与导出', Icons.download_outlined, ShellTabs.downloads),
    _Entry(
      label: '设置',
      group: '前往',
      icon: Icons.tune,
      hint: '外观、备份、WebDAV 与数据目录',
      keywords: const ['设置', 'setting', 'webdav', '备份', '外观'],
      onRun: () {
        final ctx = rootNavigatorKey.currentContext;
        if (ctx != null) showSettingsSheet(ctx);
      },
    ),
    _Entry(
      label: '开源与关于',
      group: '前往',
      icon: Icons.info_outline,
      hint: '版本信息与相关链接',
      keywords: const ['关于', 'about', '版本', '开源'],
      onRun: () {
        final ctx = rootNavigatorKey.currentContext;
        if (ctx != null) showAboutDialogBox(ctx);
      },
    ),
    _Entry(
      label: '切换外观',
      group: '前往',
      icon: Icons.brightness_6_outlined,
      hint: '跟随系统 / 浅色 / 深色 循环切换',
      keywords: const ['外观', '深色', '浅色', '主题', 'theme'],
      onRun: () => SettingsRepository.instance.cycleAppearance(),
    ),
  ];

  _Entry _nav(String label, String hint, IconData icon, int tab) {
    return _Entry(
      label: label,
      group: '前往',
      icon: icon,
      hint: hint,
      keywords: [label, hint],
      onRun: () => shellTab.value = tab,
    );
  }

  /// 我的书：书架 + 离线 + 本地导入，按书 id 去重
  List<_Entry> _bookEntries() {
    final shelf = context.read<BookshelfRepository>();
    final offline = context.read<OfflineRepository>();
    final list = <_Entry>[];
    final seen = <String>{};

    void addBook(Book book, String tag) {
      if (!seen.add(book.id)) return;
      list.add(_Entry(
        label: book.title.isEmpty ? book.id : book.title,
        group: '我的书',
        icon: Icons.auto_stories_outlined,
        hint: [tag, if (book.author.isNotEmpty) book.author].join(' · '),
        keywords: [book.title, book.author],
        onRun: () => openReader(book.id, shelf.itemOf(book.id)?.lastReadChapterId ?? ''),
      ));
    }

    for (final item in shelf.items) {
      addBook(item.book, item.lastReadChapterId.isEmpty ? '书架' : '读到 ${item.lastReadChapterTitle}');
    }
    for (final item in offline.items) {
      addBook(
        Book(id: item.bookId, title: item.title, author: '', cover: item.cover),
        '离线 ${item.percent}%',
      );
    }
    for (final local in LocalLibrary.instance.all()) {
      addBook(local.book, '本地');
    }
    return list;
  }

  /// 匹配规则：包含即命中；前缀 / 全等加权，标签越短越靠前
  List<_Entry> _filter(List<_Entry> all) {
    final q = _controller.text.trim().toLowerCase();
    if (q.isEmpty) {
      return [..._pages, ..._bookEntries().take(8)];
    }
    final scored = <(int, _Entry)>[];
    for (final e in all) {
      final haystack = [e.label, e.hint, ...e.keywords].join(' ').toLowerCase();
      if (!haystack.contains(q)) continue;
      final lower = e.label.toLowerCase();
      var score = 100 - lower.length;
      if (lower.startsWith(q)) score += 60;
      if (lower == q) score += 80;
      scored.add((score, e));
    }
    scored.sort((a, b) => b.$1.compareTo(a.$1));
    return [for (final s in scored) s.$2];
  }

  @override
  void initState() {
    super.initState();
    _controller.addListener(() => setState(() {}));
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// 把关键词交给搜索页去跑
  void _searchInApp() {
    final q = _controller.text.trim();
    if (q.isEmpty) return;
    Navigator.of(context).pop();
    shellTab.value = ShellTabs.search;
    pendingSearch.value = q;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final results = _filter([..._pages, ..._bookEntries()]);
    final query = _controller.text.trim();

    // 按分组切成连续块，组标题只在块首出现
    final blocks = <(String, List<_Entry>)>[];
    for (final e in results) {
      if (blocks.isNotEmpty && blocks.last.$1 == e.group) {
        blocks.last.$2.add(e);
      } else {
        blocks.add((e.group, [e]));
      }
    }

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 520),
        child: Container(
          decoration: BoxDecoration(
            color: c.bgPrimary,
            borderRadius: BorderRadius.circular(Radiuses.xl),
            border: Border.all(color: c.border),
            boxShadow: c.shadowLg,
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // 输入行
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 14, 12),
                child: Row(
                  children: [
                    Icon(Icons.search, size: 18, color: c.accent),
                    const SizedBox(width: 11),
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        focusNode: _focus,
                        autofocus: true,
                        textInputAction: TextInputAction.go,
                        onSubmitted: (_) {
                          if (results.isEmpty) {
                            _searchInApp();
                          } else {
                            final target = results.first;
                            Navigator.of(context).pop();
                            target.onRun();
                          }
                        },
                        style: uiStyle(size: 15, color: c.textPrimary),
                        decoration: InputDecoration(
                          isDense: true,
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: EdgeInsets.zero,
                          hintText: '搜索书名、作者，或输入页面名',
                          hintStyle: uiStyle(size: 14, color: c.textTertiary),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(color: c.bgCardAlt, borderRadius: BorderRadius.circular(Radiuses.xs)),
                      child: Text('Esc', style: monoStyle(size: 9.5, color: c.textSecondary)),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: c.border),
              Expanded(
                child: results.isEmpty
                    ? _emptyHint(query)
                    : ListView(
                        controller: _scroll,
                        padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
                        children: [
                          for (final (group, entries) in blocks) ...[
                            Padding(
                              padding: const EdgeInsets.fromLTRB(10, 9, 10, 5),
                              child: Text(group, style: eyebrowStyle(c.textTertiary)),
                            ),
                            for (final e in entries)
                              _PaletteRow(
                                entry: e,
                                onTap: () {
                                  Navigator.of(context).pop();
                                  e.onRun();
                                },
                              ),
                          ],
                        ],
                      ),
              ),
              if (query.isNotEmpty)
                Container(
                  decoration: BoxDecoration(border: Border(top: BorderSide(color: c.border))),
                  padding: const EdgeInsets.all(8),
                  child: _PaletteRow(
                    entry: _Entry(
                      label: '在番茄搜索「$query」',
                      group: '',
                      icon: Icons.travel_explore,
                      hint: '打开搜索页并查询',
                      onRun: _searchInApp,
                    ),
                    onTap: _searchInApp,
                    trailing: 'Enter',
                  ),
                ),
              // 底部键位提示
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                decoration: BoxDecoration(
                  color: c.bgSecondary,
                  border: Border(top: BorderSide(color: c.border)),
                ),
                child: Row(
                  children: [
                    const _Key('Enter'),
                    const SizedBox(width: 4),
                    Text('打开首项', style: uiStyle(size: 10.5, color: c.textTertiary)),
                    const SizedBox(width: 12),
                    const _Key('Esc'),
                    const SizedBox(width: 4),
                    Text('关闭', style: uiStyle(size: 10.5, color: c.textTertiary)),
                    const Spacer(),
                    Text('${results.length} 项结果', style: monoStyle(size: 10, color: c.textTertiary)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _emptyHint(String query) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.search_off, size: 26, color: c.textTertiary),
          const SizedBox(height: 12),
          Text(
            query.isEmpty ? '输入关键词开始' : '本地没有「$query」',
            style: uiStyle(size: 13, color: c.textSecondary),
          ),
          const SizedBox(height: 6),
          Text('按 Enter 在番茄里搜索', style: uiStyle(size: 11.5, color: c.textTertiary)),
        ],
      ),
    );
  }
}

class _PaletteRow extends StatefulWidget {
  const _PaletteRow({required this.entry, required this.onTap, this.trailing});

  final _Entry entry;
  final VoidCallback onTap;
  final String? trailing;

  @override
  State<_PaletteRow> createState() => _PaletteRowState();
}

class _PaletteRowState extends State<_PaletteRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final e = widget.entry;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          margin: const EdgeInsets.only(bottom: 1),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: _hover ? c.bgCard : Colors.transparent,
            borderRadius: BorderRadius.circular(Radiuses.md),
          ),
          child: Row(
            children: [
              Icon(e.icon, size: 15.5, color: _hover ? c.accent : c.textSecondary),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      e.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: uiStyle(size: 13, weight: FontWeight.w500, color: c.textPrimary),
                    ),
                    if (e.hint.isNotEmpty) ...[
                      const SizedBox(height: 1),
                      Text(
                        e.hint,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: uiStyle(size: 10.5, color: c.textTertiary),
                      ),
                    ],
                  ],
                ),
              ),
              if (widget.trailing != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(color: c.bgCardAlt, borderRadius: BorderRadius.circular(Radiuses.xs)),
                  child: Text(widget.trailing!, style: monoStyle(size: 9.5, color: c.textSecondary)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Key extends StatelessWidget {
  const _Key(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      margin: const EdgeInsets.only(right: 3),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
      decoration: BoxDecoration(
        color: c.bgPrimary,
        borderRadius: BorderRadius.circular(Radiuses.xs),
        border: Border.all(color: c.border),
      ),
      child: Text(label, style: monoStyle(size: 9.5, color: c.textSecondary)),
    );
  }
}
