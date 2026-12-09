/// 书架 + 书签：本地 JSON 为准，登录后与番茄云书架合并。
library;

import 'package:flutter/foundation.dart';

import '../../core/jsons.dart';
import '../../core/storage/json_store.dart';
import '../../core/storage/paths.dart';
import '../models/book.dart';
import '../models/library.dart';
import '../sources/fanqie/account_api.dart';

class BookshelfRepository extends ChangeNotifier {
  BookshelfRepository._();

  static final BookshelfRepository instance = BookshelfRepository._();

  final List<BookshelfItem> items = [];
  bool loading = false;
  bool syncing = false;

  /// 启动时外壳、书架页、登录回调都会调 load()，短时间内只真正读一次盘
  DateTime? _loadedAt;

  String get _file => AppPaths.instance.dataFile('bookshelf.json');
  String get _bookmarkFile => AppPaths.instance.dataFile('bookmarks.json');

  bool get loggedIn => AccountApi.instance.loggedIn;

  Future<void> load({bool force = false}) async {
    if (!force && _loadedAt != null && DateTime.now().difference(_loadedAt!) < const Duration(seconds: 3)) {
      loading = false;
      notifyListeners();
      return;
    }
    loading = items.isEmpty;
    notifyListeners();
    final data = await JsonStore.read(_file, fallback: const []);
    items
      ..clear()
      ..addAll((data is List ? data : const [])
          .whereType<Map>()
          .map((e) => BookshelfItem.fromJson(Map<String, dynamic>.from(e))));
    loading = false;
    _loadedAt = DateTime.now();
    notifyListeners();
    if (loggedIn) {
      try {
        await sync();
      } catch (e) {
        if (kDebugMode) debugPrint('书架同步失败：$e');
      }
    }
  }

  Future<void> _persist() async {
    await JsonStore.write(_file, items.map((e) => e.toJson()).toList());
    notifyListeners();
  }

  /// 拉取云书架，覆盖本地（本地作为离线缓存）；同一本书本地读得更新时保留本地进度
  Future<void> sync() async {
    if (syncing || !loggedIn) return;
    syncing = true;
    notifyListeners();
    try {
      final cloud = await AccountApi.instance.getCloudShelf();
      final localMap = {for (final i in items) i.book.id: i};
      final merged = <BookshelfItem>[];
      for (final c in cloud) {
        final l = localMap[c.book.id];
        if (l == null) {
          merged.add(c);
          continue;
        }
        final book = Book(
          id: c.book.id,
          title: c.book.title.isNotEmpty ? c.book.title : l.book.title,
          author: c.book.author.isNotEmpty ? c.book.author : l.book.author,
          cover: c.book.cover.isNotEmpty ? c.book.cover : l.book.cover,
          description: c.book.description.isNotEmpty ? c.book.description : l.book.description,
          category: c.book.category.isNotEmpty ? c.book.category : l.book.category,
          wordCount: c.book.wordCount > 0 ? c.book.wordCount : l.book.wordCount,
          status: c.book.status,
          latestChapter: c.book.latestChapter.isNotEmpty ? c.book.latestChapter : l.book.latestChapter,
        );
        final localNewer = l.lastReadChapterId.isNotEmpty &&
            (c.lastReadChapterId.isEmpty || l.updatedAt.compareTo(c.updatedAt) > 0);
        final sameChapter = c.lastReadChapterId == l.lastReadChapterId;
        merged.add(BookshelfItem(
          book: book,
          lastReadChapterId: localNewer ? l.lastReadChapterId : c.lastReadChapterId,
          lastReadChapterTitle: localNewer
              ? l.lastReadChapterTitle
              : (c.lastReadChapterTitle.isNotEmpty ? c.lastReadChapterTitle : (sameChapter ? l.lastReadChapterTitle : '')),
          lastReadParaIndex: localNewer ? l.lastReadParaIndex : (sameChapter ? l.lastReadParaIndex : null),
          progress: localNewer ? l.progress : c.progress,
          addedAt: c.addedAt.isNotEmpty ? c.addedAt : l.addedAt,
          updatedAt: localNewer ? l.updatedAt : c.updatedAt,
          // 分组来自云书架，以云端为准（本地书没有分组则为空）
          groupId: c.groupId.isNotEmpty ? c.groupId : l.groupId,
          groupName: c.groupName.isNotEmpty ? c.groupName : l.groupName,
        ));
      }
      // 本地独有的书（导入的本地书、或上次没同步成功的）保留在末尾
      final cloudIds = cloud.map((e) => e.book.id).toSet();
      merged.addAll(items.where((i) => !cloudIds.contains(i.book.id)));
      items
        ..clear()
        ..addAll(merged);
      await _persist();
    } catch (e) {
      if (kDebugMode) debugPrint('书架同步失败：$e');
      rethrow;
    } finally {
      syncing = false;
      notifyListeners();
    }
  }

  /// 登录后把本地独有的书传到云书架
  Future<int> uploadLocal() async {
    if (!loggedIn) return 0;
    final cloud = await AccountApi.instance.getCloudShelf();
    final cloudIds = cloud.map((e) => e.book.id).toSet();
    final pending = items.where((i) => !cloudIds.contains(i.book.id) && !isLocalBook(i.book.id)).toList();
    for (final item in pending.reversed) {
      await AccountApi.instance.addToCloudShelf(item.book.id);
    }
    await sync();
    return pending.length;
  }

  bool isInShelf(String bookId) => items.any((i) => i.book.id == bookId);

  BookshelfItem? itemOf(String bookId) {
    for (final i in items) {
      if (i.book.id == bookId) return i;
    }
    return null;
  }

  Future<void> add(Book book) async {
    if (loggedIn && !isLocalBook(book.id)) {
      await AccountApi.instance.addToCloudShelf(book.id);
    }
    if (isInShelf(book.id)) return;
    final now = DateTime.now().toUtc().toIso8601String();
    items.insert(0, BookshelfItem(book: book, addedAt: now, updatedAt: now));
    await _persist();
  }

  Future<void> remove(String bookId) async {
    if (loggedIn && !isLocalBook(bookId)) {
      await AccountApi.instance.removeFromCloudShelf(bookId);
    }
    items.removeWhere((i) => i.book.id == bookId);
    await _persist();
  }

  /// 当前章变了就更新进度（登录时同步云端）
  Future<void> updateProgress(String bookId, String chapterId, String chapterTitle, int index, int total) async {
    final item = itemOf(bookId);
    if (item == null) return;
    final progress = total > 0 ? ((index + 1) / total).clamp(0.0, 1.0) : 0.0;
    final chapterChanged = item.lastReadChapterId != chapterId;
    if (!chapterChanged && (item.lastReadChapterTitle == chapterTitle && (item.progress - progress).abs() < 0.0001)) {
      return;
    }
    item
      ..lastReadChapterId = chapterId
      ..lastReadChapterTitle = chapterTitle
      ..progress = progress
      ..updatedAt = DateTime.now().toUtc().toIso8601String();
    if (chapterChanged) item.lastReadParaIndex = 0;
    await _persist();
    if (loggedIn && !isLocalBook(bookId)) {
      try {
        await AccountApi.instance.updateProgress(bookId: bookId, itemId: chapterId, index: index, progress: progress);
      } catch (_) {
        // 进度同步失败不打扰阅读，下次同步时以本地较新的进度为准
      }
    }
  }

  Future<void> savePosition(String bookId, String chapterId, int paraIndex) async {
    final item = itemOf(bookId);
    if (item == null) return;
    // 只有「同一章 + 同一段」才跳过；章号还没记过（首次阅读）时也要写，
    // 否则 lastReadChapterId 永远为空，下次打开只能回到第一章。
    if (item.lastReadChapterId == chapterId && item.lastReadParaIndex == paraIndex) return;
    item
      ..lastReadChapterId = chapterId
      ..lastReadParaIndex = paraIndex;
    item.updatedAt = DateTime.now().toUtc().toIso8601String();
    await _persist();
  }

  // ------------------------------------------------------------------ 书签
  Future<List<Bookmark>> bookmarks(String bookId) async {
    final data = await JsonStore.read(_bookmarkFile, fallback: const {});
    final list = data is Map ? data[bookId] : null;
    if (list is! List) return [];
    return list.whereType<Map>().map((e) => Bookmark.fromJson(Map<String, dynamic>.from(e))).toList();
  }

  Future<void> saveBookmarks(String bookId, List<Bookmark> list) async {
    final raw = await JsonStore.read(_bookmarkFile, fallback: <String, dynamic>{});
    final map = raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
    if (list.isEmpty) {
      map.remove(bookId);
    } else {
      map[bookId] = list.map((e) => e.toJson()).toList();
    }
    await JsonStore.write(_bookmarkFile, map);
  }

  /// 本地导入的书 id 形如 local_xxxx，不参与云端同步
  static bool isLocalBook(String id) => id.startsWith('local_');

  /// 备份 / 恢复用
  Future<List<Map<String, dynamic>>> exportForBackup() async => items.map((e) => e.toJson()).toList();

  Future<void> importFromBackup(List<dynamic> data) async {
    final incoming = data.whereType<Map>().map((e) => BookshelfItem.fromJson(Map<String, dynamic>.from(e))).toList();
    for (final item in incoming) {
      if (isInShelf(item.book.id)) continue;
      items.add(item);
    }
    await _persist();
  }

  /// 应用里有用的统计
  int get count => items.length;
  bool containsId(String id) => truthy(id) && isInShelf(id);
}
