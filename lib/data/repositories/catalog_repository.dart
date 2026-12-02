/// 书目详情与目录的缓存：同一本书 10 分钟内只拉一次，退回详情页不用再等。
library;

import '../models/book.dart';
import '../sources/fanqie/web_api.dart';
import 'local_library.dart';
import 'offline_repository.dart';

class Catalog {
  Catalog({this.book, required this.chapters, required this.at});

  final Book? book;
  final List<Chapter> chapters;
  final DateTime at;
}

class CatalogRepository {
  CatalogRepository._();

  static final CatalogRepository instance = CatalogRepository._();

  static const Duration _ttl = Duration(minutes: 10);
  static const int _maxBooks = 6;

  final Map<String, Catalog> _cache = {};
  final Map<String, Future<Catalog>> _inflight = {};

  Catalog? peek(String bookId) {
    final hit = _cache[bookId];
    if (hit == null) return null;
    if (DateTime.now().difference(hit.at) > _ttl) {
      _cache.remove(bookId);
      return null;
    }
    _cache.remove(bookId);
    _cache[bookId] = hit;
    return hit;
  }

  Future<Catalog> load(String bookId) {
    final hit = peek(bookId);
    if (hit != null) return Future.value(hit);
    final running = _inflight[bookId];
    if (running != null) return running;

    final future = () async {
      // 本地导入的书直接取本地章节
      final local = LocalLibrary.instance.of(bookId);
      if (local != null) {
        final entry = Catalog(
          book: local.book,
          chapters: LocalLibrary.instance.chaptersOf(bookId),
          at: DateTime.now(),
        );
        _cache[bookId] = entry;
        return entry;
      }
      final web = WebApi.instance;
      final results = await Future.wait([web.getBookDetail(bookId), web.getChapters(bookId)]);
      var book = results[0] as Book?;
      var chapters = results[1] as List<Chapter>;
      // 断网时用离线包里的详情与目录
      if (chapters.isEmpty) {
        chapters = OfflineRepository.instance.catalog(bookId) ?? const [];
      }
      book ??= OfflineRepository.instance.detail(bookId);
      if (book == null && chapters.isEmpty) {
        throw StateError('书籍信息获取失败');
      }
      final entry = Catalog(book: book, chapters: chapters, at: DateTime.now());
      if (book != null) {
        _cache[bookId] = entry;
        while (_cache.length > _maxBooks) {
          _cache.remove(_cache.keys.first);
        }
      }
      return entry;
    }();

    _inflight[bookId] = future;
    future.whenComplete(() => _inflight.remove(bookId));
    return future;
  }

  Future<List<Chapter>> chapters(String bookId) async {
    final hit = peek(bookId);
    if (hit != null) return hit.chapters;
    return (await load(bookId)).chapters;
  }

  void invalidate(String bookId) => _cache.remove(bookId);
}
