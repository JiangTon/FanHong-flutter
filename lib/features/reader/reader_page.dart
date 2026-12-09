/// 阅读页：连续章节流、翻页模式、目录与书签、Aa 设置与全屏。
library;

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/desktop_window.dart';

import '../../app/navigation.dart';
import '../../data/models/book.dart';
import '../../data/models/library.dart';
import '../../data/repositories/bookshelf_repository.dart';
import '../../data/repositories/catalog_repository.dart';
import '../../data/repositories/chapter_repository.dart';
import '../../data/repositories/local_library.dart';
import '../../data/repositories/settings_repository.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/widgets/common.dart';
import 'audio_bar.dart';
import 'paged_view.dart';
import 'settings_panel.dart';
import 'toc_drawer.dart';

class _Segment {
  _Segment(this.chapter);

  final Chapter chapter;
  String content = '';
  List<int> paraIdx = const [];
  List<ComicImage> images = const [];
  String? error;
  bool get ready => content.isNotEmpty || images.isNotEmpty;
}

class ReaderPage extends StatefulWidget {
  const ReaderPage({super.key, required this.bookId, required this.chapterId});

  final String bookId;
  final String chapterId;

  @override
  State<ReaderPage> createState() => _ReaderPageState();
}

class _ReaderPageState extends State<ReaderPage> {
  List<Chapter> _chapters = const [];
  final List<_Segment> _segments = [];
  final Map<String, GlobalKey> _segKeys = {};
  int _current = 0;
  bool _loading = true;
  String? _error;

  bool _chrome = true;
  bool _tocOpen = false;
  bool _settingsOpen = false;
  bool _fullscreen = false;
  bool _appending = false;

  double _ratio = 0;
  /// 当前章的比例是否可信：正文没加载完、位置还没恢复时不能拿 0 去覆盖已存位置
  bool _ratioValid = false;

  /// 正在按书架里的记录定位：这期间任何滚动（包括 jumpTo(0)）都不算读数
  bool _restoring = false;

  /// 正文区的上边距：段落在视口里「算作顶部」的 y 坐标（顶部工具条下方）
  static const double _contentTopInset = 96;

  /// 最近一次算出的段号：dispose 时控件已经拆掉、量不到位置，用它兜底
  int? _lastPara;
  /// 章内进度用独立的 ValueNotifier：滚动时只刷新右下角那行小字，
  /// 不重建整页正文（长章节重建一次要重新排版几百段）
  final ValueNotifier<double> _ratioNotifier = ValueNotifier<double>(0);
  Timer? _saveTimer;
  DateTime _lastTrack = DateTime.fromMillisecondsSinceEpoch(0);

  final ScrollController _scroll = ScrollController();
  PageController _page = PageController();
  List<PageSlice> _pages = const [];
  int _pageIndex = 0;
  String? _pageSig;
  bool _restored = false;

  List<Bookmark> _bookmarks = const [];

  // ------------------------------------------------------------------ 听书
  /// 听书条是否打开
  bool _listenOpen = false;
  /// 打开时从哪一段开始（段评同款 idx，10000 = 标题）
  int _listenPara = 0;
  /// 正在读的段落在正文里的下标，null 表示没在跟读
  final ValueNotifier<int?> _listenIndex = ValueNotifier<int?>(null);
  /// 每个章节块的段落 GlobalKey，跟读时用来精确滚动
  final Map<String, List<GlobalKey>> _paraKeys = {};
  /// 读者最后一次手动滚动的时间：刚滚过就先别抢滚动位置
  DateTime _lastUserScroll = DateTime.fromMillisecondsSinceEpoch(0);
  bool _autoScrolling = false;

  SettingsRepository get _settings => context.read<SettingsRepository>();

  /// 缓存一份仓库引用：dispose 时 context 已失效，不能再 context.read，
  /// 但退出前要把最后一次位置落盘。
  BookshelfRepository? _shelfCache;
  BookshelfRepository get _shelf => _shelfCache ??= context.read<BookshelfRepository>();

  bool get _isComic => _segments.any((s) => s.images.isNotEmpty);
  bool get _paged => _settings.reader.readingMode == ReadingMode.page && !_isComic;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _loadCatalog();
    _loadBookmarks();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _fullscreen = await DesktopWindow.isFullScreen();
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    // 关页面前把最后 700ms 内还没落盘的位置写掉，否则退出即丢
    _flushPosition();
    _ratioNotifier.dispose();
    _listenIndex.dispose();
    _scroll.dispose();
    _page.dispose();
    DesktopWindow.setFullScreen(false);
    super.dispose();
  }

  Future<void> _loadBookmarks() async {
    final list = await _shelf.bookmarks(widget.bookId);
    if (mounted) setState(() => _bookmarks = list);
  }

  Future<void> _loadCatalog() async {
    try {
      var chapters = await CatalogRepository.instance.chapters(widget.bookId);
      if (chapters.isEmpty) {
        chapters = LocalLibrary.instance.chaptersOf(widget.bookId);
      }
      if (chapters.isEmpty) throw StateError('目录为空，检查网络后重试');
      ChapterRepository.instance.registerBook(widget.bookId, chapters.map((e) => e.id).toList());
      var index = chapters.indexWhere((c) => c.id == widget.chapterId);
      if (index < 0) index = 0;
      if (!mounted) return;
      setState(() {
        _chapters = chapters;
        _current = index;
        _loading = false;
      });
      await _openChapter(index);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e'.replaceFirst('Bad state: ', '').replaceFirst('HttpError: ', '');
      });
    }
  }

  Future<void> _openChapter(int index) async {
    if (index < 0 || index >= _chapters.length) return;
    final chapter = _chapters[index];
    final seg = _Segment(chapter);
    // 这一章记着上次读到的段：先别回章首，等正文到了直接定位过去。
    // 否则 jumpTo(0) 会被 _track 当成「读者在章首」，退出时把 0 写回书架。
    final saved = _shelf.itemOf(widget.bookId);
    final resumePara = (saved != null && saved.lastReadChapterId == chapter.id) ? (saved.lastReadParaIndex ?? 0) : 0;
    final willRestore = resumePara > 0;
    setState(() {
      _segments
        ..clear()
        ..add(seg);
      _current = index;
      _ratio = 0;
      _ratioValid = false;
      _restoring = willRestore;
      _lastPara = null;
      _ratioNotifier.value = 0;
      _restored = false;
      _listenIndex.value = null;
      _segmentKeysReset(chapter);
      _pages = const [];
      _pageIndex = 0;
      _pageSig = null;
    });
    _loadSegment(seg);
    // 目录跳章、详情页直接开某章、听书跟读换章都不会经过滚动，
    // 这里主动记一次，否则章号只有「滚动跨章」时才写，等于没记。
    _updateShelfProgress();
    // 回到章首（有进度要恢复时交给 _restorePosition 定位）
    if (!willRestore && _scroll.hasClients) _scroll.jumpTo(0);
    if (!willRestore && _page.hasClients) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _page.hasClients) _page.jumpToPage(0);
      });
    }
  }

  void _segmentKeysReset(Chapter chapter) {
    _segKeys
      ..clear()
      ..[chapter.id] = GlobalKey();
  }

  Future<void> _loadSegment(_Segment seg) async {
    if (seg.ready) return;
    try {
      final data = await ChapterRepository.instance.get(seg.chapter.id);
      if (!mounted) return;
      setState(() {
        seg
          ..content = data.content
          ..paraIdx = data.paraIdx
          ..images = data.images
          ..error = null;
      });
      if (!_restored) _restorePosition(seg);
    } catch (e) {
      if (!mounted) return;
      setState(() => seg.error = '$e'.replaceFirst('HttpError: ', ''));
      // 正文没取到，恢复也就无从谈起，别让「恢复中」一直挂着挡住进度保存
      _restoring = false;
    }
  }

  /// 书架里记着上次的章内位置时跳回去。
  ///
  /// 按段落本身的渲染位置定位（不是 maxScrollExtent × 比例）：段落高度不等，
  /// 比例换算会差好几行；而且底部 padding 也算进了滚动范围，越靠后偏得越多。
  void _restorePosition(_Segment seg) {
    final item = _shelf.itemOf(widget.bookId);
    final para = item?.lastReadParaIndex;
    if (item == null || item.lastReadChapterId != seg.chapter.id || para == null || para <= 0) {
      _restoring = false;
      return;
    }
    final total = splitParagraphs(seg.content).length;
    if (total <= 1) {
      _restoring = false;
      return;
    }
    final ratio = (para / total).clamp(0.0, 1.0);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_paged) {
        final target = (ratio * _pages.length).floor().clamp(0, math.max(0, _pages.length - 1)).toInt();
        if (_page.hasClients) _page.jumpToPage(target);
        _pageIndex = target;
      } else if (_scroll.hasClients) {
        final keys = _paraKeys[seg.chapter.id];
        final key = (keys != null && para < keys.length) ? keys[para] : null;
        final box = key?.currentContext?.findRenderObject();
        final max = _scroll.position.maxScrollExtent;
        if (box is RenderBox) {
          // 把这一段顶到正文区上沿：先算出「贴视口顶」需要的偏移，再往下让 96
          try {
            final reveal = RenderAbstractViewport.of(box).getOffsetToReveal(box, 0.0).offset;
            _scroll.jumpTo((reveal - _contentTopInset).clamp(0.0, max));
          } catch (_) {
            _scroll.jumpTo((max * ratio).clamp(0.0, max));
          }
        } else {
          _scroll.jumpTo((max * ratio).clamp(0.0, max));
        }
      }
      _ratio = ratio;
      _ratioNotifier.value = ratio;
      _lastPara = para;
      _ratioValid = true;
      _restored = true;
      _restoring = false;
    });
  }

  Future<void> _appendNext() async {
    if (_appending) return;
    final last = _segments.isEmpty ? null : _segments.last;
    if (last == null) return;
    final index = _chapters.indexWhere((c) => c.id == last.chapter.id);
    if (index < 0 || index + 1 >= _chapters.length) return;
    _appending = true;
    final next = _Segment(_chapters[index + 1]);
    setState(() {
      _segments.add(next);
      _segKeys[next.chapter.id] = GlobalKey();
    });
    await _loadSegment(next);
    _appending = false;
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    if (!_autoScrolling) _lastUserScroll = DateTime.now();
    if (_scroll.position.extentAfter < 1200) _appendNext();
    final now = DateTime.now();
    if (now.difference(_lastTrack).inMilliseconds < 120) return;
    _lastTrack = now;
    _track();
  }

  /// 用每个章节块的 RenderBox 判断视口顶部落在哪一章、章内比例多少
  void _track() {
    final bodyBox = context.findRenderObject();
    if (bodyBox is! RenderBox) return;
    final viewportTop = 0.0;
    for (var i = 0; i < _segments.length; i++) {
      final key = _segKeys[_segments[i].chapter.id];
      final box = key?.currentContext?.findRenderObject();
      if (box is! RenderBox) continue;
      final top = box.localToGlobal(Offset.zero).dy;
      final bottom = top + box.size.height;
      if (bottom > viewportTop + 4) {
        final ratio = box.size.height <= 0 ? 0.0 : ((viewportTop - top) / box.size.height).clamp(0.0, 1.0);
        final index = _chapters.indexWhere((c) => c.id == _segments[i].chapter.id);
        if (index >= 0) {
          // 恢复定位过程中（jumpTo(0)、jumpTo(段落)）的滚动不算读者读数
          if (!_restoring) _ratioValid = true;
          if (index != _current) {
            setState(() {
              _current = index;
              _ratio = ratio;
            });
            _updateShelfProgress();
          } else if ((_ratio - ratio).abs() > 0.005) {
            _ratio = ratio;
            _ratioNotifier.value = ratio;
          }
          _scheduleSave();
        }
        break;
      }
    }
  }

  void _updateShelfProgress() {
    final ch = _chapters[_current];
    _shelf.updateProgress(widget.bookId, ch.id, ch.title, _current, _chapters.length);
  }

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 700), _savePosition);
  }

  /// 视口顶部那一段的下标：按段落实际渲染位置算，比 ratio × 段数准
  int _topParaIndex(_Segment seg) {
    final total = splitParagraphs(seg.content).length;
    final keys = _paraKeys[seg.chapter.id];
    if (keys == null || keys.isEmpty) {
      return total == 0 ? 0 : (_ratio * total).round().clamp(0, total - 1);
    }
    // 段落按文档顺序排列，位置单调递增，二分找第一个「底边越过正文区上沿」的；
    // 都越过了（读到章末、下面是留白）就取最后一段
    var lo = 0;
    var hi = keys.length - 1;
    var found = keys.length - 1;
    var measured = false;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      final box = keys[mid].currentContext?.findRenderObject();
      if (box is! RenderBox) {
        lo = mid + 1;
        continue;
      }
      measured = true;
      final top = box.localToGlobal(Offset.zero).dy;
      if (top + box.size.height > _contentTopInset) {
        found = mid;
        hi = mid - 1;
      } else {
        lo = mid + 1;
      }
    }
    // 控件已经拆掉（退出时 flush）一个都量不到：用上次算好的段号，别乱猜
    if (!measured) return _lastPara ?? (total == 0 ? 0 : (_ratio * total).round().clamp(0, total - 1));
    return found;
  }

  /// 当前章与章内段号；正文还没到就返回 null（此时不能写位置）
  (String, int)? _currentPosition() {
    if (_chapters.isEmpty || _current < 0 || _current >= _chapters.length) return null;
    final ch = _chapters[_current];
    final seg = _segments.firstWhere((s) => s.chapter.id == ch.id, orElse: () => _Segment(ch));
    if (seg.content.isEmpty) return null;
    final total = splitParagraphs(seg.content).length;
    if (total == 0) return (ch.id, 0);
    final para = _topParaIndex(seg).clamp(0, total - 1);
    _lastPara = para;
    return (ch.id, para);
  }

  void _savePosition() {
    final shelf = _shelfCache;
    if (shelf == null || !_ratioValid || _restoring) return;
    final pos = _currentPosition();
    if (pos == null) return;
    shelf.savePosition(widget.bookId, pos.$1, pos.$2);
  }

  /// 关页面前补一次保存：滚动后 700ms 内退出，计时器会被 dispose 掉
  void _flushPosition() {
    _saveTimer?.cancel();
    _saveTimer = null;
    _savePosition();
  }

  Future<void> _toggleBookmark() async {
    if (_chapters.isEmpty) return;
    final ch = _chapters[_current];
    final seg = _segments.firstWhere((s) => s.chapter.id == ch.id, orElse: () => _Segment(ch));
    final paras = splitParagraphs(seg.content);
    // 与进度用同一套「视口顶部那一段」的算法，书签才不会落到隔壁段
    final para = paras.isEmpty ? 0 : _topParaIndex(seg).clamp(0, paras.length - 1);
    final exists = _bookmarks.any((b) => b.chapterId == ch.id && b.para == para);
    List<Bookmark> next;
    if (exists) {
      next = _bookmarks.where((b) => !(b.chapterId == ch.id && b.para == para)).toList();
    } else {
      final excerpt = paras.isEmpty ? '' : paras[para].text;
      next = [
        ..._bookmarks,
        Bookmark(
          chapterId: ch.id,
          chapterTitle: ch.title,
          para: para,
          excerpt: excerpt.length > 40 ? excerpt.substring(0, 40) : excerpt,
          createdAt: DateTime.now().millisecondsSinceEpoch,
        ),
      ]..sort((a, b) {
          final ai = _chapters.indexWhere((c) => c.id == a.chapterId);
          final bi = _chapters.indexWhere((c) => c.id == b.chapterId);
          return ai == bi ? a.para.compareTo(b.para) : ai.compareTo(bi);
        });
    }
    setState(() => _bookmarks = next);
    await _shelf.saveBookmarks(widget.bookId, next);
    if (mounted) showToast(context, exists ? '已删除书签' : '已添加书签');
  }

  Future<void> _removeBookmark(Bookmark b) async {
    final next = _bookmarks.where((e) => !(e.chapterId == b.chapterId && e.para == b.para)).toList();
    setState(() => _bookmarks = next);
    await _shelf.saveBookmarks(widget.bookId, next);
  }

  void _jumpToChapter(Chapter chapter, {int? para}) {
    final index = _chapters.indexWhere((c) => c.id == chapter.id);
    if (index < 0) return;
    _savePosition();
    setState(() => _tocOpen = false);
    _openChapter(index).then((_) {
      if (para != null && para > 0 && mounted) {
        final item = _shelf.itemOf(widget.bookId);
        // 通过临时位置恢复：把 para 写回书架再触发一次定位
        if (item != null) {
          item.lastReadParaIndex = para;
          _restored = false;
          // 立刻落盘：万一恢复还没触发用户就关页面，位置也不会退回去
          _shelf.savePosition(widget.bookId, chapter.id, para);
          final seg = _segments.isEmpty ? null : _segments.first;
          if (seg != null && seg.ready) _restorePosition(seg);
        }
      }
    });
  }

  void _goChapter(int delta) {
    final target = _current + delta;
    if (target < 0 || target >= _chapters.length) return;
    _jumpToChapter(_chapters[target]);
  }

  Future<void> _toggleFullscreen() async {
    final next = !_fullscreen;
    await DesktopWindow.setFullScreen(next);
    if (mounted) setState(() => _fullscreen = next);
  }

  Future<void> _toggleShelf() async {
    final book = CatalogRepository.instance.peek(widget.bookId)?.book ?? LocalLibrary.instance.of(widget.bookId)?.book;
    if (_shelf.isInShelf(widget.bookId)) {
      await _shelf.remove(widget.bookId);
      if (mounted) showToast(context, '已从书架移除');
      return;
    }
    if (book == null) {
      if (mounted) showToast(context, '没取到书籍信息，稍后再试', error: true);
      return;
    }
    await _shelf.add(book);
    if (mounted) showToast(context, '已加入书架');
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      if (_settingsOpen) {
        setState(() => _settingsOpen = false);
      } else if (_tocOpen) {
        setState(() => _tocOpen = false);
      } else {
        _savePosition();
        popToShell();
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyB) {
      _toggleBookmark();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyF) {
      _toggleFullscreen();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyS && HardwareKeyboard.instance.isControlPressed) {
      // 占位：Ctrl+S 留给后续导出
      return KeyEventResult.handled;
    }
    if (_paged) {
      if (key == LogicalKeyboardKey.arrowRight || key == LogicalKeyboardKey.arrowDown || key == LogicalKeyboardKey.pageDown) {
        if (_pageIndex >= _pages.length - 1) {
          _goChapter(1);
        } else if (_page.hasClients) {
          _page.nextPage(duration: const Duration(milliseconds: 180), curve: Curves.easeOut);
        }
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.arrowLeft || key == LogicalKeyboardKey.arrowUp || key == LogicalKeyboardKey.pageUp) {
        if (_pageIndex <= 0) {
          _goChapter(-1);
        } else if (_page.hasClients) {
          _page.previousPage(duration: const Duration(milliseconds: 180), curve: Curves.easeOut);
        }
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      _scrollBy(60);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      _scrollBy(-60);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      _goChapter(1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      _goChapter(-1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.pageDown || key == LogicalKeyboardKey.space) {
      final h = MediaQuery.sizeOf(context).height;
      _scrollBy(event.logicalKey == LogicalKeyboardKey.space && HardwareKeyboard.instance.isShiftPressed ? -(h - 120) : (h - 120));
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.pageUp) {
      final h = MediaQuery.sizeOf(context).height;
      _scrollBy(-(h - 120));
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  // ------------------------------------------------------------------ 听书

  /// 从当前阅读位置开始听：把「第几段」换算成段评同款的段落 idx
  void _startListen() {
    if (_chapters.isEmpty) return;
    final ch = _chapters[_current];
    final seg = _segments.firstWhere((s) => s.chapter.id == ch.id, orElse: () => _Segment(ch));
    final total = splitParagraphs(seg.content).length;
    var index = total == 0 ? 0 : (_ratio * total).floor().clamp(0, total - 1);
    var para = 0;
    // 这一行可能没有 idx（不在时间轴上），取它后面第一个有 idx 的段
    for (var i = index; i < seg.paraIdx.length; i++) {
      if (seg.paraIdx[i] >= 0) {
        para = seg.paraIdx[i];
        break;
      }
    }
    setState(() {
      _listenOpen = true;
      _listenPara = para;
    });
  }

  void _stopListen() {
    setState(() => _listenOpen = false);
    _listenIndex.value = null;
  }

  /// 听书跑到别的章节时，正文跟过去
  void _followChapter(String chapterId) {
    final index = _chapters.indexWhere((c) => c.id == chapterId);
    if (index >= 0 && index != _current) _openChapter(index);
  }

  /// 读到某一段：高亮并滚动（翻页模式按比例跳页）
  void _followPoint(String chapterId, int para) {
    if (!_listenOpen) return;
    final chapter = _chapters.isEmpty ? null : _chapters[_current];
    if (chapter == null || chapter.id != chapterId) return;
    final seg = _segments.firstWhere((s) => s.chapter.id == chapterId, orElse: () => _Segment(chapter));
    if (!seg.ready) return;

    final index = seg.paraIdx.indexOf(para);
    if (index < 0) return;
    _listenIndex.value = index;

    // 刚手动滚过就先不抢：读者自己在看别处
    if (DateTime.now().difference(_lastUserScroll) < const Duration(seconds: 4)) return;

    if (_paged) {
      final total = splitParagraphs(seg.content).length;
      if (total <= 0 || _pages.isEmpty) return;
      final target = (index / total * _pages.length).floor().clamp(0, _pages.length - 1);
      if (target != _pageIndex && _page.hasClients) {
        _page.animateToPage(target, duration: const Duration(milliseconds: 220), curve: Curves.easeOut);
      }
      return;
    }

    final keys = _paraKeys[chapterId];
    if (keys == null || index >= keys.length) return;
    final ctx = keys[index].currentContext;
    if (ctx == null) return;
    _autoScrolling = true;
    Scrollable.ensureVisible(
      ctx,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOut,
      alignment: 0.3,
    ).whenComplete(() => _autoScrolling = false);
  }

  void _scrollBy(double delta) {
    if (!_scroll.hasClients) return;
    final max = _scroll.position.maxScrollExtent;
    final target = (_scroll.offset + delta).clamp(0.0, max);
    _scroll.animateTo(target, duration: const Duration(milliseconds: 140), curve: Curves.easeOut);
  }

  Chapter? get _chapter => _chapters.isEmpty ? null : _chapters[_current];

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsRepository>().reader;
    final appDark = Theme.of(context).brightness == Brightness.dark;
    final palette = readerPalette(settings, appDark, comic: _isComic);
    final chapter = _chapter;

    if (_loading) {
      return Scaffold(
        backgroundColor: palette.bg,
        body: Center(child: Text('加载中…', style: TextStyle(color: palette.secondary, fontSize: 13))),
      );
    }
    if (_error != null || chapter == null) {
      return Scaffold(
        backgroundColor: palette.bg,
        body: Stack(
          children: [
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_error ?? '章节不存在', style: TextStyle(color: palette.text, fontSize: 14)),
                  const SizedBox(height: 14),
                  AppButton(
                    label: '重试',
                    onPressed: () {
                      setState(() {
                        _loading = true;
                        _error = null;
                      });
                      _loadCatalog();
                    },
                  ),
                ],
              ),
            ),
            Positioned(top: 16, left: 16, child: AppButton(label: '返回', dense: true, icon: Icons.arrow_back, onPressed: popToShell)),
          ],
        ),
      );
    }

    final marked = _bookmarks.any((b) => b.chapterId == chapter.id);
    final inShelf = _shelf.isInShelf(widget.bookId);

    return Scaffold(
      backgroundColor: palette.bg,
      body: Focus(
        autofocus: true,
        onKeyEvent: _onKey,
        child: MouseRegion(
          onHover: (e) {
            final h = MediaQuery.sizeOf(context).height;
            if (e.localPosition.dy < 72 || e.localPosition.dy > h - 90) {
              if (!_chrome) setState(() => _chrome = true);
            }
          },
          child: Stack(
            children: [
              Positioned.fill(
                child: _paged
                    ? _buildPaged(settings, palette, chapter)
                    : _buildScroll(settings, palette),
              ),
              // 顶部拖动条 + 窗口按钮：阅读页是全屏页，盖住了主界面的无边框窗口控制，
              // 这里补回来，否则在阅读页无法拖动窗口、无法最小化。
              if (Platform.isWindows || Platform.isLinux)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 112,
                  height: 34,
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onPanStart: (_) => DesktopWindow.startDragging(),
                    onDoubleTap: DesktopWindow.toggleMaximize,
                  ),
                ),
              // 顶栏
              AnimatedPositioned(
                duration: const Duration(milliseconds: 220),
                top: _chrome || _settingsOpen || _tocOpen ? 12 : -70,
                left: 0,
                right: 0,
                child: _Header(
                  chapter: chapter,
                  colors: palette,
                  marked: marked,
                  inShelf: inShelf,
                  fullscreen: _fullscreen,
                  onBack: () {
                    _savePosition();
                    popToShell();
                  },
                  onToc: () => setState(() {
                    _tocOpen = true;
                    _settingsOpen = false;
                  }),
                  onBookmark: _toggleBookmark,
                  onShelf: _toggleShelf,
                  onDetail: () => openBook(widget.bookId),
                  listening: _listenOpen,
                  onListen: _segments.isNotEmpty && _segments.first.ready
                      ? () => (_listenOpen ? _stopListen() : _startListen())
                      : null,
                  onFullscreen: _toggleFullscreen,
                  onSettings: () => setState(() {
                    _settingsOpen = !_settingsOpen;
                    _tocOpen = false;
                  }),
                ),
              ),
              // 全书进度：右下角一圈细环 + 章节/百分比
              Positioned(
                right: 22,
                bottom: 22,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 200),
                  opacity: _chrome ? 1 : 0,
                  child: _ProgressHud(
                    colors: palette,
                    paged: _paged,
                    chapter: _current,
                    total: _chapters.length,
                    page: _pageIndex,
                    pages: _pages.length,
                    ratio: _ratioNotifier,
                  ),
                ),
              ),
              // 底部导航
              AnimatedPositioned(
                duration: const Duration(milliseconds: 220),
                bottom: _chrome || _settingsOpen || _tocOpen ? 18 : -70,
                left: 0,
                right: 0,
                child: Center(
                  child: _BottomNav(
                    colors: palette,
                    chapters: _chapters,
                    current: _current,
                    onToc: () => setState(() {
                      _tocOpen = true;
                      _settingsOpen = false;
                    }),
                    onPrev: _current > 0 ? () => _goChapter(-1) : null,
                    onNext: _current < _chapters.length - 1 ? () => _goChapter(1) : null,
                    onSeek: (i) => _jumpToChapter(_chapters[i]),
                  ),
                ),
              ),
              // 听书条：放在底栏上方，不挡住翻章操作
              if (_listenOpen)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: _chrome || _settingsOpen || _tocOpen ? 78 : 18,
                  child: Center(
                    child: AudioBar(
                      bookId: widget.bookId,
                      bookTitle: CatalogRepository.instance.peek(widget.bookId)?.book?.title ??
                          LocalLibrary.instance.of(widget.bookId)?.book.title ??
                          '',
                      chapters: _chapters,
                      startChapterId: chapter.id,
                      startPara: _listenPara,
                      colors: palette,
                      onChapter: _followChapter,
                      onPoint: _followPoint,
                      onClose: _stopListen,
                    ),
                  ),
                ),
              // 点空白处收起抽屉的遮罩：必须排在抽屉**前面**（Stack 后画的在上面），
              // 否则它会盖住抽屉，把章节行、书签的点击全吃掉。
              if (_tocOpen)
                Positioned.fill(
                  child: GestureDetector(
                    onTap: () => setState(() => _tocOpen = false),
                    child: Container(color: Colors.black.withValues(alpha: 0.12)),
                  ),
                ),
              // 目录抽屉
              AnimatedPositioned(
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                top: 0,
                bottom: 0,
                left: _tocOpen ? 0 : -360,
                child: TocDrawer(
                  bookTitle: CatalogRepository.instance.peek(widget.bookId)?.book?.title ??
                      LocalLibrary.instance.of(widget.bookId)?.book.title ??
                      '',
                  chapters: _chapters,
                  currentId: chapter.id,
                  bookmarks: _bookmarks,
                  colors: palette,
                  onSelect: (c) => _jumpToChapter(c),
                  onSelectBookmark: (b) {
                    // 书签指向的章节可能已经不在目录里（换源 / 目录变了），别让 firstWhere 抛
                    final index = _chapters.indexWhere((c) => c.id == b.chapterId);
                    if (index < 0) return;
                    _jumpToChapter(_chapters[index], para: b.para);
                  },
                  onRemoveBookmark: _removeBookmark,
                  onClose: () => setState(() => _tocOpen = false),
                ),
              ),
              AnimatedPositioned(
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                top: 0,
                bottom: 0,
                left: _tocOpen ? 342 : -360,
                child: const SizedBox(width: 1),
              ),
              // Aa 面板
              if (_settingsOpen)
                Positioned(
                  top: 54,
                  right: 18,
                  child: SettingsPanel(
                    comic: _isComic,
                    colors: palette,
                    onClose: () => setState(() => _settingsOpen = false),
                  ),
                ),
              // 窗口按钮放最上层，避免被居中的顶栏玻璃条遮住
              if (Platform.isWindows || Platform.isLinux)
                Positioned(top: 5, right: 8, child: _ReaderWindowButtons(colors: palette, chrome: _chrome)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildScroll(ReaderSettings settings, ({Color bg, Color text, Color secondary, Color border, Color accent}) palette) {
    if (_segments.isEmpty) {
      return Center(child: Text('加载中…', style: TextStyle(color: palette.secondary, fontSize: 13)));
    }
    final textStyle = readerFontStyle(settings, color: palette.text);
    final width = _isComic
        ? (settings.comicWidth > 0 ? settings.comicWidth : MediaQuery.sizeOf(context).height * 9 / 16)
        : settings.pageWidth;
    return Scrollbar(
      controller: _scroll,
      child: ListView.builder(
        controller: _scroll,
        padding: const EdgeInsets.only(top: 86, bottom: 84),
        itemCount: _segments.length,
        itemBuilder: (context, i) {
          final seg = _segments[i];
          return Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: width + 64),
              child: Padding(
                key: _segKeys[seg.chapter.id],
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (i > 0) const SizedBox(height: 64),
                    if (!_isComic)
                      Padding(
                        padding: EdgeInsets.only(top: i == 0 ? 2 : 44, bottom: settings.fontSize * 1.4),
                        child: SizedBox(
                          width: double.infinity,
                          child: Text(
                            seg.chapter.title,
                            textAlign: TextAlign.center,
                            style: textStyle.copyWith(
                              fontSize: settings.fontSize * 1.32,
                              fontWeight: FontWeight.w600,
                              height: 1.5,
                              letterSpacing: 1.2,
                            ),
                          ),
                        ),
                      ),
                    if (seg.images.isNotEmpty)
                      for (final img in seg.images)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(maxWidth: width),
                            child: AspectRatio(
                              aspectRatio: img.width > 0 && img.height > 0 ? img.width / img.height : 9 / 16,
                              child: Image.network(img.url, fit: BoxFit.contain, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
                            ),
                          ),
                        )
                    else if (seg.content.isNotEmpty)
                      ..._paragraphRows(seg, settings, textStyle, palette)
                    else if (seg.error != null)
                      _ErrorBlock(
                        message: seg.error!,
                        palette: palette,
                        onRetry: () => _loadSegment(seg),
                        onNext: _current + 1 < _chapters.length ? () => _goChapter(1) : null,
                      )
                    else
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 32),
                        child: Text('正在加载…', style: TextStyle(fontSize: 12.5, color: palette.secondary)),
                      ),
                    if (i == _segments.length - 1 && _current + 1 < _chapters.length)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Center(
                          child: AppButton(label: '下一章', dense: true, onPressed: () => _goChapter(1)),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// 段落行：包一层高亮容器，并保留 GlobalKey 供跟读精确滚动。
  /// 高亮只在段落下标变化时刷新，读到哪段就亮哪段。
  List<Widget> _paragraphRows(
    _Segment seg,
    ReaderSettings settings,
    TextStyle textStyle,
    ({Color bg, Color text, Color secondary, Color border, Color accent}) palette,
  ) {
    final paras = splitParagraphs(seg.content);
    final keys = _paraKeys.putIfAbsent(seg.chapter.id, () => List.generate(paras.length, (_) => GlobalKey()));
    if (keys.length < paras.length) {
      keys.addAll(List.generate(paras.length - keys.length, (_) => GlobalKey()));
    }
    return [
      for (var i = 0; i < paras.length; i++)
        _ParaRow(
          key: keys[i],
          index: i,
          active: _listenIndex,
          highlight: palette.accent.withValues(alpha: 0.12),
          child: Padding(
            padding: EdgeInsets.only(bottom: settings.paraSpacing * settings.fontSize),
            child: Text(
              settings.indent ? '　　${paras[i].text}' : paras[i].text,
              style: textStyle,
              textAlign: TextAlign.justify,
            ),
          ),
        ),
    ];
  }

  Widget _buildPaged(ReaderSettings settings, ({Color bg, Color text, Color secondary, Color border, Color accent}) palette, Chapter chapter) {
    final seg = _segments.firstWhere((s) => s.chapter.id == chapter.id, orElse: () => _Segment(chapter));
    if (!seg.ready) {
      return Center(
        child: seg.error != null
            ? _ErrorBlock(
                        message: seg.error!,
                        palette: palette,
                        onRetry: () => _loadSegment(seg),
                        onNext: _current + 1 < _chapters.length ? () => _goChapter(1) : null,
                      )
            : Text('加载中…', style: TextStyle(color: palette.secondary, fontSize: 13)),
      );
    }
    final size = MediaQuery.sizeOf(context);
    final width = math.min(settings.pageWidth, size.width - 160);
    final height = size.height - 150;
    final style = readerFontStyle(settings, color: palette.text);
    final sig = '${chapter.id}|${seg.content.length}|${size.width.round()}x${size.height.round()}|'
        '${settings.fontSize}|${settings.lineHeight}|${settings.pageWidth}|${settings.fontFamily}|${settings.paraSpacing}|${settings.indent}';
    if (sig != _pageSig) {
      _pageSig = sig;
      _pages = paginate(
        content: seg.content,
        settings: settings,
        style: style,
        maxWidth: width,
        maxHeight: height,
        title: chapter.title,
      );
      if (_pageIndex >= _pages.length) _pageIndex = 0;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _page.hasClients && _pageIndex > 0) _page.jumpToPage(_pageIndex);
      });
    }
    return Column(
      children: [
        const SizedBox(height: 52),
        Expanded(
          child: Center(
            child: SizedBox(
              width: width + 16,
              child: PagedView(
                pages: _pages,
                settings: settings,
                style: style,
                colors: palette,
                title: chapter.title,
                controller: _page,
                onPageChanged: (i) {
                  setState(() {
                    _pageIndex = i;
                    _ratio = _pages.isEmpty ? 0 : i / _pages.length;
                    if (!_restoring) _ratioValid = true;
                  });
                  _scheduleSave();
                  if (i >= _pages.length - 2) _appendNext();
                },
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.chapter,
    required this.colors,
    required this.marked,
    required this.inShelf,
    required this.fullscreen,
    required this.onBack,
    required this.onToc,
    required this.onBookmark,
    required this.onShelf,
    required this.onDetail,
    required this.listening,
    required this.onListen,
    required this.onFullscreen,
    required this.onSettings,
  });

  final Chapter chapter;
  final ({Color bg, Color text, Color secondary, Color border, Color accent}) colors;
  final bool marked;
  final bool inShelf;
  final bool fullscreen;
  final VoidCallback onBack;
  final VoidCallback onToc;
  final VoidCallback onBookmark;
  final VoidCallback onShelf;
  final VoidCallback onDetail;
  final bool listening;
  final VoidCallback? onListen;
  final VoidCallback onFullscreen;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    final c = colors;
    final sep = Container(width: 1, height: 16, color: c.border, margin: const EdgeInsets.symmetric(horizontal: 3));
    return Center(
      child: _Glass(
        colors: c,
        height: 42,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _ReaderTool(icon: Icons.arrow_back_ios_new, tip: '返回（Esc）', colors: c, onTap: onBack, size: 14),
            sep,
            _ReaderTool(icon: Icons.format_list_bulleted, tip: '目录（T）', colors: c, onTap: onToc),
            const SizedBox(width: 4),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 210),
              child: Text(
                chapter.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: c.secondary),
              ),
            ),
            const SizedBox(width: 4),
            sep,
            _ReaderTool(
              icon: marked ? Icons.bookmark : Icons.bookmark_border,
              tip: marked ? '删除书签（B）' : '添加书签（B）',
              colors: c,
              active: marked,
              onTap: onBookmark,
            ),
            _ReaderTool(
              icon: inShelf ? Icons.star : Icons.star_border,
              tip: inShelf ? '移出书架' : '加入书架',
              colors: c,
              active: inShelf,
              onTap: onShelf,
            ),
            _ReaderTool(
              icon: Icons.graphic_eq,
              tip: listening ? '关闭听书（A）' : '听书（A）',
              colors: c,
              active: listening,
              onTap: onListen,
            ),
            _ReaderTool(icon: Icons.info_outline, tip: '书籍详情', colors: c, onTap: onDetail),
            _ReaderTool(
              icon: fullscreen ? Icons.fullscreen_exit : Icons.fullscreen,
              tip: fullscreen ? '退出全屏（F）' : '全屏（F）',
              colors: c,
              onTap: onFullscreen,
            ),
            _ReaderTool(icon: Icons.text_fields, tip: '阅读设置', colors: c, onTap: onSettings, label: 'Aa'),
          ],
        ),
      ),
    );
  }
}

/// 阅读器里的小工具按钮：悬停才浮出底色，平时不打扰正文
class _ReaderTool extends StatefulWidget {
  const _ReaderTool({
    required this.colors,
    required this.tip,
    this.icon,
    this.label,
    this.onTap,
    this.active = false,
    this.size = 15.5,
    this.danger = false,
  });

  final ({Color bg, Color text, Color secondary, Color border, Color accent}) colors;
  final String tip;
  final IconData? icon;
  final String? label;
  final VoidCallback? onTap;
  final bool active;
  final double size;
  final bool danger;

  @override
  State<_ReaderTool> createState() => _ReaderToolState();
}

class _ReaderToolState extends State<_ReaderTool> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.colors;
    final enabled = widget.onTap != null;
    final hovered = _hover && enabled;
    final fg = hovered && widget.danger
        ? Colors.white
        : (widget.active ? c.accent : (enabled ? c.secondary : c.secondary.withValues(alpha: 0.35)));
    return Tooltip(
      message: widget.tip,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 110),
            height: 30,
            constraints: const BoxConstraints(minWidth: 30),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: hovered && widget.danger
                  ? const Color(0xFFC0392B)
                  : (widget.active
                      ? c.accent.withValues(alpha: 0.14)
                      : (hovered ? c.text.withValues(alpha: 0.06) : Colors.transparent)),
              borderRadius: BorderRadius.circular(8),
            ),
            child: widget.label != null
                ? Text(
                    widget.label!,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: fg,
                      fontFamily: widget.label == 'Aa' ? AppFonts.serif : null,
                    ),
                  )
                : Icon(widget.icon, size: widget.size, color: fg),
          ),
        ),
      ),
    );
  }
}

/// 阅读页的窗口按钮：全屏阅读页盖住了主界面控制条，这里补最小化/最大化/关闭。
/// 跟随沉浸模式（chrome）显隐，隐藏时不可点，避免挡住正文。
class _ReaderWindowButtons extends StatelessWidget {
  const _ReaderWindowButtons({required this.colors, required this.chrome});

  final ({Color bg, Color text, Color secondary, Color border, Color accent}) colors;
  final bool chrome;

  @override
  Widget build(BuildContext context) {
    final c = colors;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: chrome ? 1 : 0,
      child: IgnorePointer(
        ignoring: !chrome,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _winBtn(Icons.remove, '最小化', c, DesktopWindow.minimize),
            _winBtn(Icons.crop_square, '最大化/还原', c, DesktopWindow.toggleMaximize),
            _winBtn(Icons.close, '关闭', c, DesktopWindow.close, danger: true),
          ],
        ),
      ),
    );
  }

  Widget _winBtn(
    IconData icon,
    String tip,
    ({Color bg, Color text, Color secondary, Color border, Color accent}) c,
    VoidCallback onTap, {
    bool danger = false,
  }) {
    return _ReaderTool(icon: icon, tip: tip, colors: c, onTap: onTap, size: 14, danger: danger);
  }
}

/// 毛玻璃底板：阅读器悬浮工具条与听书条共用
class _Glass extends StatelessWidget {
  const _Glass({
    required this.child,
    required this.colors,
    this.height,
    this.padding = EdgeInsets.zero,
    this.radius = 12,
  });

  final Widget child;
  final ({Color bg, Color text, Color secondary, Color border, Color accent}) colors;
  final double? height;
  final EdgeInsetsGeometry padding;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final c = colors;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.16), blurRadius: 28, offset: const Offset(0, 10)),
          BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 3, offset: const Offset(0, 1)),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Container(
            height: height,
            padding: padding,
            decoration: BoxDecoration(
              color: Color.alphaBlend(Colors.white.withValues(alpha: 0.55), c.bg),
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(color: c.border),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// 右下角阅读进度：细环 + 章节位置
class _ProgressHud extends StatelessWidget {
  const _ProgressHud({
    required this.colors,
    required this.paged,
    required this.chapter,
    required this.total,
    required this.page,
    required this.pages,
    required this.ratio,
  });

  final ({Color bg, Color text, Color secondary, Color border, Color accent}) colors;
  final bool paged;
  final int chapter;
  final int total;
  final int page;
  final int pages;
  final ValueListenable<double> ratio;

  @override
  Widget build(BuildContext context) {
    final c = colors;
    Widget row(double value, String label) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                value: value.clamp(0.0, 1.0),
                strokeWidth: 2.2,
                backgroundColor: c.border,
                valueColor: AlwaysStoppedAnimation(c.accent),
              ),
            ),
            const SizedBox(width: 9),
            Text(label, style: TextStyle(fontSize: 10.5, color: c.secondary, fontFeatures: const [ui.FontFeature.tabularFigures()])),
          ],
        );

    if (paged) {
      final value = pages <= 1 ? 1.0 : (page + 1) / pages;
      return row(value, '第 ${chapter + 1}/${total} 章 · ${page + 1}/${math.max(1, pages)} 页');
    }
    return ValueListenableBuilder<double>(
      valueListenable: ratio,
      builder: (context, r, _) => row(r, '第 ${chapter + 1}/$total 章 · 本章 ${(r * 100).round()}%'),
    );
  }
}

class _BottomNav extends StatelessWidget {
  const _BottomNav({
    required this.colors,
    required this.chapters,
    required this.current,
    required this.onToc,
    required this.onPrev,
    required this.onNext,
    required this.onSeek,
  });

  final ({Color bg, Color text, Color secondary, Color border, Color accent}) colors;
  final List<Chapter> chapters;
  final int current;
  final VoidCallback onToc;
  final VoidCallback? onPrev;
  final VoidCallback? onNext;
  final ValueChanged<int> onSeek;

  @override
  Widget build(BuildContext context) {
    final c = colors;
    return _Glass(
      colors: c,
      height: 44,
      radius: 14,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _navText('目录', onToc, c),
          _navText('上一章', onPrev, c),
          SizedBox(
            width: 190,
            child: SliderTheme(
              data: SliderThemeData(
                trackHeight: 3,
                activeTrackColor: c.accent,
                inactiveTrackColor: c.border,
                thumbColor: c.accent,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 4.5),
                overlayShape: SliderComponentShape.noOverlay,
              ),
              child: Slider(
                min: 0,
                max: math.max(1, chapters.length - 1).toDouble(),
                value: current.clamp(0, math.max(1, chapters.length - 1)).toDouble(),
                onChanged: chapters.length < 2 ? null : (v) => onSeek(v.round()),
              ),
            ),
          ),
          _navText('下一章', onNext, c),
        ],
      ),
    );
  }

  Widget _navText(String label, VoidCallback? onTap, ({Color bg, Color text, Color secondary, Color border, Color accent}) c) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            color: onTap == null ? c.secondary.withValues(alpha: 0.35) : c.secondary,
          ),
        ),
      ),
    );
  }
}

class _ErrorBlock extends StatelessWidget {
  const _ErrorBlock({required this.message, required this.palette, required this.onRetry, this.onNext});

  final String message;
  final ({Color bg, Color text, Color secondary, Color border, Color accent}) palette;
  final VoidCallback onRetry;
  final VoidCallback? onNext;

  /// 把技术细节折成人话，原始信息留在里面供排查
  String _friendly(String raw) {
    if (raw.contains('FormatException') || raw.contains('解析')) {
      return '正文格式异常，已尝试自动修复仍未成功。可以点重试，或到设置里清理正文缓存后再打开。';
    }
    if (raw.contains('空响应') || raw.contains('密钥') || raw.contains('设备')) {
      return '接口暂时没有返回内容（${raw.replaceFirst('HttpError: ', '')}）。稍等片刻重试通常可以恢复。';
    }
    if (raw.contains('timeout') || raw.contains('网络') || raw.contains('Socket')) {
      return '网络请求超时或不可用，检查网络后重试。';
    }
    if (raw.contains('未能获取') || raw.contains('没取到')) {
      return '这一章可能需要登录或购买后才能阅读；也可以先看下一章。';
    }
    return raw.replaceFirst('HttpError: ', '');
  }
  @override
  Widget build(BuildContext context) {
    final c = palette;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: c.border.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('这一章没取到正文', style: TextStyle(fontSize: 13, color: c.text)),
          const SizedBox(height: 4),
          Text(
            _friendly(message),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11.5, height: 1.6, color: c.secondary),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              AppButton(label: '重试', dense: true, onPressed: onRetry),
              const SizedBox(width: 8),
              AppButton(
                label: '下一章',
                dense: true,
                kind: AppButtonKind.ghost,
                onPressed: onNext,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 正文里的一段：听书跟读时给当前段加一层淡色底。
/// 用 ValueListenableBuilder 只让这一段自己重建，不牵动整章。
class _ParaRow extends StatelessWidget {
  const _ParaRow({
    super.key,
    required this.index,
    required this.active,
    required this.highlight,
    required this.child,
  });

  final int index;
  final ValueListenable<int?> active;
  final Color highlight;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int?>(
      valueListenable: active,
      child: child,
      builder: (context, value, built) {
        if (value != index) return built!;
        return Container(
          margin: const EdgeInsets.symmetric(horizontal: -6),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(color: highlight, borderRadius: BorderRadius.circular(4)),
          child: built,
        );
      },
    );
  }
}
