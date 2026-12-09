/// 书籍详情：简介、目录、离线下载、导出 TXT / EPUB。
library;

import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/navigation.dart';
import '../../app/shell.dart';
import '../../core/desktop_window.dart';
import '../../core/storage/paths.dart';
import '../../data/models/book.dart';
import '../../data/models/library.dart';
import '../../data/repositories/bookshelf_repository.dart';
import '../../data/repositories/catalog_repository.dart';
import '../../data/repositories/offline_repository.dart';
import '../../data/services/export_service.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/widgets/common.dart';

class BookDetailPage extends StatefulWidget {
  const BookDetailPage({super.key, required this.bookId});

  final String bookId;

  @override
  State<BookDetailPage> createState() => _BookDetailPageState();
}

class _BookDetailPageState extends State<BookDetailPage> {
  Book? _book;
  List<Chapter> _chapters = const [];
  bool _loading = true;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final cached = CatalogRepository.instance.peek(widget.bookId);
    if (cached != null) {
      setState(() {
        _book = cached.book;
        _chapters = cached.chapters;
        _loading = false;
      });
    }
    try {
      final entry = await CatalogRepository.instance.load(widget.bookId);
      if (!mounted) return;
      setState(() {
        _book = entry.book;
        _chapters = entry.chapters;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e'.replaceFirst('HttpError: ', '');
      });
    }
  }

  /// 上次读到的那一章在目录里的下标；没记录 / 章节对不上时返回 -1
  int _resumeIndex(BookshelfRepository shelf) {
    final chapterId = shelf.itemOf(widget.bookId)?.lastReadChapterId ?? '';
    if (chapterId.isEmpty || _chapters.isEmpty) return -1;
    return _chapters.indexWhere((c) => c.id == chapterId);
  }

  Future<void> _toggleShelf() async {
    final book = _book;
    if (book == null) return;
    final shelf = context.read<BookshelfRepository>();
    try {
      if (shelf.isInShelf(book.id)) {
        await shelf.remove(book.id);
      } else {
        await shelf.add(book);
      }
      if (mounted) showToast(context, shelf.isInShelf(book.id) ? '已加入书架' : '已从书架移除');
    } catch (e) {
      if (mounted) showToast(context, '$e', error: true);
    }
  }

  Future<void> _toggleOffline() async {
    final offline = context.read<OfflineRepository>();
    final item = offline.of(widget.bookId);
    setState(() => _busy = true);
    try {
      if (item == null || item.state == OfflineState.paused || item.state == OfflineState.error || item.state == OfflineState.done) {
        await offline.start(widget.bookId);
      } else if (item.state == OfflineState.downloading) {
        await offline.pause(widget.bookId);
      }
    } catch (e) {
      if (mounted) showToast(context, '$e'.replaceFirst('Bad state: ', ''), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _export({required bool epub}) async {
    final book = _book;
    if (book == null || _chapters.isEmpty) return;
    final safe = '${book.title}${book.author.isEmpty ? '' : ' - ${book.author}'}'
        .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    final location = await getSaveLocation(
      suggestedName: '$safe.${epub ? 'epub' : 'txt'}',
      acceptedTypeGroups: [
        XTypeGroup(label: epub ? 'EPUB' : 'TXT', extensions: [epub ? 'epub' : 'txt']),
      ],
    );
    if (location == null) return;
    if (!mounted) return;

    final progress = ValueNotifier<(int, int)>((0, _chapters.length));
    final failed = ValueNotifier<String?>('');

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: context.colors.bgPrimary,
        title: Text(epub ? '正在导出 EPUB' : '正在导出 TXT', style: const TextStyle(fontSize: 15)),
        content: SizedBox(
          width: 320,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ValueListenableBuilder<(int, int)>(
                valueListenable: progress,
                builder: (context, v, _) {
                  final ratio = v.$2 == 0 ? 0.0 : v.$1 / v.$2;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: LinearProgressIndicator(value: ratio, minHeight: 4),
                      ),
                      const SizedBox(height: 8),
                      Text('${v.$1} / ${v.$2} 章', style: TextStyle(fontSize: 12, color: context.colors.textSecondary)),
                    ],
                  );
                },
              ),
              const SizedBox(height: 8),
              Text('已缓存与已离线的章节会直接使用，其余按 6 秒间隔请求',
                  style: TextStyle(fontSize: 11.5, color: context.colors.textSecondary)),
              ValueListenableBuilder<String?>(
                valueListenable: failed,
                builder: (context, v, _) => v == null
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(v, style: TextStyle(fontSize: 11.5, color: context.colors.danger)),
                      ),
              ),
            ],
          ),
        ),
      ),
    );

    try {
      final result = await ExportService.export(
        book: book,
        chapters: _chapters,
        targetDir: AppPaths.instance.exportsDir,
        epub: epub,
        targetPath: location.path,
        onProgress: (done, total) => progress.value = (done, total),
      );
      progress.value = (result.chapters, _chapters.length);
      if (mounted) Navigator.of(context, rootNavigator: true).pop();
      if (mounted) {
        showToast(
          context,
          '已导出 ${result.chapters} 章${result.missing > 0 ? '，${result.missing} 章未取到正文' : ''}',
        );
      }
    } catch (e) {
      if (mounted) Navigator.of(context, rootNavigator: true).pop();
      if (mounted) showToast(context, '导出失败：$e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final shelf = context.watch<BookshelfRepository>();
    final offline = context.watch<OfflineRepository>();
    final item = offline.of(widget.bookId);
    final book = _book;

    return Scaffold(
      backgroundColor: c.bgPrimary,
      body: Column(
        children: [
          _TopBar(onBack: () => popPage()),
          Expanded(
            child: _loading && book == null
                ? const Center(child: Skeleton(width: 600, height: 220, radius: 12))
                : book == null
                    ? EmptyState(title: _error ?? '书籍不存在', action: AppButton(label: '重试', onPressed: _load))
                    : CustomScrollView(
                        slivers: [
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(contentPadding, 8, contentPadding, 0),
                              child: _Header(
                                book: book,
                                inShelf: shelf.isInShelf(book.id),
                                hasProgress: _resumeIndex(shelf) > 0,
                                offline: item,
                                busy: _busy,
                                onRead: () {
                                  if (_chapters.isEmpty) return;
                                  // 接着上次读的那章开，没记录过才从第一章开始
                                  final resume = _resumeIndex(shelf);
                                  openReader(book.id, _chapters[resume < 0 ? 0 : resume].id);
                                },
                                onToggleShelf: _toggleShelf,
                                onToggleOffline: _toggleOffline,
                                onDeleteOffline: () => offline.delete(book.id),
                                onExport: _export,
                              ),
                            ),
                          ),
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(contentPadding, 0, contentPadding, 0),
                              child: SectionHeader(
                                title: '目录',
                                trailing: Text('${_chapters.length} 章', style: uiStyle(size: 11, color: c.textTertiary)),
                              ),
                            ),
                          ),
                          SliverPadding(
                            padding: EdgeInsets.symmetric(horizontal: contentPadding - 8),
                            sliver: SliverGrid(
                              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                                maxCrossAxisExtent: 268,
                                mainAxisExtent: 32,
                                crossAxisSpacing: 4,
                                mainAxisSpacing: 2,
                              ),
                              delegate: SliverChildBuilderDelegate(
                                (context, i) => _ChapterRow(
                                  chapter: _chapters[i],
                                  index: i + 1,
                                  onTap: () => openReader(book.id, _chapters[i].id),
                                ),
                                childCount: _chapters.length,
                              ),
                            ),
                          ),
                          const SliverToBoxAdapter(child: SizedBox(height: 40)),
                        ],
                      ),
          ),
        ],
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final desktop = Platform.isWindows || Platform.isLinux;
    return SizedBox(
      height: 48,
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 120, 0),
            child: Row(
              children: [
                AppButton(label: '返回', dense: true, kind: AppButtonKind.ghost, icon: Icons.arrow_back, onPressed: onBack),
                const SizedBox(width: 10),
                Text('详情', style: uiStyle(size: 11, color: c.textTertiary)),
              ],
            ),
          ),
          // 详情页是整页路由，盖住了主界面的无边框窗口控制，这里补回拖动热区与窗口按钮，
          // 否则在详情页既拖不动窗口、也最小化 / 关不掉。
          if (desktop)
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
          if (desktop) const Positioned(top: 4, right: 8, child: WindowButtons()),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.book,
    required this.inShelf,
    required this.hasProgress,
    required this.offline,
    required this.busy,
    required this.onRead,
    required this.onToggleShelf,
    required this.onToggleOffline,
    required this.onDeleteOffline,
    required this.onExport,
  });

  final Book book;
  final bool inShelf;

  /// 书架里记着上次读到哪一章 —— 有进度时按钮写「继续阅读」
  final bool hasProgress;
  final OfflineItem? offline;
  final bool busy;
  final VoidCallback onRead;
  final VoidCallback onToggleShelf;
  final VoidCallback onToggleOffline;
  final VoidCallback onDeleteOffline;
  final Future<void> Function({required bool epub}) onExport;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final off = offline;
    final meta = [
      if (book.author.isNotEmpty) book.author,
      if (book.category.isNotEmpty) book.category,
      if (book.wordCount > 0) '${(book.wordCount / 10000).toStringAsFixed(1)} 万字',
      book.status,
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 156,
            height: 224,
            child: CoverFrame(child: BookCover(url: book.cover, title: book.title, author: book.author)),
          ),
          const SizedBox(width: 26),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 小标签行：题材与状态放在标题上方，眼睛先扫类型再读书名
                Wrap(
                  spacing: 7,
                  runSpacing: 6,
                  children: [
                    if (book.category.isNotEmpty) Tag(book.category),
                    if (book.status.isNotEmpty)
                      Tag(book.status, accent: book.status.contains('完结')),
                    if (off?.state == OfflineState.done) const Tag('已离线'),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  book.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: displayStyle(size: 28, color: c.textPrimary, letterSpacing: -0.6),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 5,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (var i = 0; i < meta.length; i++) ...[
                      if (i > 0)
                        Container(width: 2.5, height: 2.5, decoration: BoxDecoration(color: c.textTertiary, shape: BoxShape.circle)),
                      Text(meta[i], style: uiStyle(size: 12, color: c.textSecondary)),
                    ],
                  ],
                ),
                if (book.latestChapter.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Text('最新', style: eyebrowStyle(c.accent)),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          book.latestChapter,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: uiStyle(size: 11.5, color: c.textTertiary),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 14),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: Text(
                    book.description.isEmpty ? '暂无简介' : book.description,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: uiStyle(size: 12.5, height: 1.85, color: c.textSecondary),
                  ),
                ),
                const SizedBox(height: 18),
                Wrap(
                  spacing: 9,
                  runSpacing: 9,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    AppButton(label: hasProgress ? '继续阅读' : '开始阅读', kind: AppButtonKind.primary, icon: Icons.play_arrow_rounded, onPressed: onRead),
                    AppButton(label: inShelf ? '移出书架' : '加入书架', icon: inShelf ? Icons.bookmark : Icons.bookmark_border, onPressed: onToggleShelf),
                    _OfflineButton(item: off, busy: busy, onTap: onToggleOffline, onDelete: onDeleteOffline),
                    AppButton(label: '导出 TXT', icon: Icons.description_outlined, onPressed: () => onExport(epub: false)),
                    AppButton(label: '导出 EPUB', icon: Icons.menu_book_outlined, onPressed: () => onExport(epub: true)),
                  ],
                ),
                if (off != null && off.state == OfflineState.done && off.failed > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text('${off.failed} 章没取到正文（多半是付费章节），其余已保存在本地',
                        style: uiStyle(size: 11.5, color: c.textTertiary)),
                  ),
                if (off != null && off.state == OfflineState.error && off.error.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(off.error, style: uiStyle(size: 11.5, color: c.danger)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OfflineButton extends StatelessWidget {
  const _OfflineButton({required this.item, required this.busy, required this.onTap, required this.onDelete});

  final OfflineItem? item;
  final bool busy;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final it = item;
    if (it == null) {
      return AppButton(
        label: busy ? '准备中…' : '下载离线',
        icon: Icons.cloud_download_outlined,
        busy: busy,
        onPressed: onTap,
      );
    }
    if (it.state == OfflineState.downloading) {
      return GestureDetector(
        onTap: onTap,
        child: Tooltip(
          message: '点击暂停',
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(border: Border.all(color: c.border), borderRadius: BorderRadius.circular(8)),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.pause, size: 14, color: c.textSecondary),
                const SizedBox(width: 8),
                SizedBox(
                  width: 90,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: LinearProgressIndicator(value: it.percent / 100, minHeight: 4),
                  ),
                ),
                const SizedBox(width: 8),
                Text('${it.done} / ${it.total} 章', style: TextStyle(fontSize: 12, color: c.textSecondary)),
              ],
            ),
          ),
        ),
      );
    }
    if (it.state == OfflineState.done) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppButton(label: '已离线 ${it.done} 章', icon: Icons.offline_pin_outlined, onPressed: onTap),
          const SizedBox(width: 6),
          IconAction(icon: Icons.delete_outline, tooltip: '删除离线文件', onPressed: onDelete),
        ],
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppButton(
          label: '${it.state == OfflineState.error ? '下载出错' : '已暂停'} ${it.done} / ${it.total}，继续',
          icon: Icons.play_arrow,
          onPressed: onTap,
        ),
        const SizedBox(width: 6),
        IconAction(icon: Icons.delete_outline, tooltip: '删除离线文件', onPressed: onDelete),
      ],
    );
  }
}

class _ChapterRow extends StatefulWidget {
  const _ChapterRow({required this.chapter, required this.onTap, this.index = 0});

  final Chapter chapter;
  final VoidCallback onTap;
  final int index;

  @override
  State<_ChapterRow> createState() => _ChapterRowState();
}

class _ChapterRowState extends State<_ChapterRow> {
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
          duration: const Duration(milliseconds: 110),
          padding: const EdgeInsets.symmetric(horizontal: 9),
          decoration: BoxDecoration(
            color: _hover ? c.bgCard : Colors.transparent,
            borderRadius: BorderRadius.circular(Radiuses.sm),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 28,
                child: Text(
                  widget.index > 0 ? '${widget.index}' : '',
                  style: monoStyle(size: 9.5, color: _hover ? c.textTertiary : c.textTertiary.withValues(alpha: 0.8)),
                ),
              ),
              Expanded(
                child: Text(
                  widget.chapter.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: uiStyle(size: 12.5, color: _hover ? c.textPrimary : c.textSecondary),
                ),
              ),
              if (widget.chapter.isVip)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                  decoration: BoxDecoration(color: c.accentSoft, borderRadius: BorderRadius.circular(Radiuses.xs)),
                  child: Text('VIP', style: uiStyle(size: 8.5, weight: FontWeight.w700, color: c.accent)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
