/// 离线下载：整本正文存进 `offline/<书 id>/`，与正文缓存分开放，缓存清理删不到这里。
///
/// 目录结构：meta.json（下载状态）、catalog.json（详情 + 目录，断网时顶替网页接口）、
/// chapters/<章节 id>.json。下载在后台跑，页面关掉也不停，进度通过 ChangeNotifier 广播。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../core/jsons.dart';
import '../../core/storage/json_store.dart';
import '../../core/storage/paths.dart';
import '../models/book.dart';
import '../models/library.dart';
import 'chapter_repository.dart';
import '../sources/fanqie/web_api.dart';

/// 一次取几章。接口单次可带 30 章，取 20 是折中：批太少网络往返占比高，
/// 批太大单次失败的重试代价高。
const int _batch = 20;

/// 同时在飞几批。实测同一设备并发会掉章，所以固定 1（串行），
/// 速度靠压缩请求间隔拿到（6 秒 → 0.7 秒）。
const int _waves = 1;

const int _maxErrors = 3;

class OfflineRepository extends ChangeNotifier {
  OfflineRepository._();

  static final OfflineRepository instance = OfflineRepository._();

  final List<OfflineItem> items = [];
  final Map<String, OfflineItem> _byId = {};
  bool loaded = false;

  final Map<String, bool> _pause = {};
  final Map<String, bool> _deleted = {};
  final Set<String> _running = {};

  bool _polling = false;

  @override
  void dispose() {
    super.dispose();
  }

  String _metaFile(String bookId) => '${AppPaths.instance.offlineDir(bookId).path}${Platform.pathSeparator}meta.json';
  String _catalogFile(String bookId) => '${AppPaths.instance.offlineDir(bookId).path}${Platform.pathSeparator}catalog.json';
  File _chapterFile(String bookId, String itemId) => File(
      '${AppPaths.instance.offlineChaptersDir(bookId).path}${Platform.pathSeparator}$itemId.json');

  // ------------------------------------------------------------------ 读取
  Future<void> ensureLoaded() async {
    if (loaded) return;
    await refresh();
  }

  Future<void> refresh() async {
    final dir = AppPaths.instance.offlineRoot;
    final found = <OfflineItem>[];
    try {
      if (dir.existsSync()) {
        for (final e in dir.listSync()) {
          if (e is! Directory) continue;
          final meta = File('${e.path}${Platform.pathSeparator}meta.json');
          if (!meta.existsSync()) continue;
          try {
            final decoded = jsonDecode(meta.readAsStringSync());
            if (decoded is Map) {
              final item = OfflineItem.fromJson(Map<String, dynamic>.from(decoded));
              // 上次没下完就退出了：显示成暂停
              if (item.state == OfflineState.downloading && !_running.contains(item.bookId)) {
                item.state = OfflineState.paused;
              }
              found.add(item);
            }
          } catch (_) {}
        }
      }
    } catch (_) {}
    found.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    items
      ..clear()
      ..addAll(found);
    _byId
      ..clear()
      ..addEntries(found.map((e) => MapEntry(e.bookId, e)));
    loaded = true;
    notifyListeners();
    _schedulePoll();
  }

  void _schedulePoll() {
    if (_polling) return;
    if (!items.any((e) => e.state == OfflineState.downloading)) return;
    _polling = true;
    Timer(const Duration(milliseconds: 1200), () async {
      _polling = false;
      await refresh();
    });
  }

  OfflineItem? of(String bookId) => _byId[bookId];

  bool has(String itemId) {
    for (final item in items) {
      if (_chapterFile(item.bookId, itemId).existsSync()) return true;
    }
    return false;
  }

  ChapterContent? read(String itemId) {
    for (final item in items) {
      final f = _chapterFile(item.bookId, itemId);
      if (!f.existsSync()) continue;
      try {
        final decoded = jsonDecode(f.readAsStringSync());
        return decoded is Map ? ChapterContent.fromJson(Map<String, dynamic>.from(decoded)) : null;
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  /// 下载时存下的目录，断网时顶替网页接口
  List<Chapter>? catalog(String bookId) {
    try {
      final f = File(_catalogFile(bookId));
      if (!f.existsSync()) return null;
      final data = jsonDecode(f.readAsStringSync());
      final list = data is Map ? data['chapters'] : null;
      if (list is! List || list.isEmpty) return null;
      return list
          .whereType<Map>()
          .map((e) => Chapter.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (_) {
      return null;
    }
  }

  Book? detail(String bookId) {
    try {
      final f = File(_catalogFile(bookId));
      if (!f.existsSync()) return null;
      final data = jsonDecode(f.readAsStringSync());
      final d = data is Map ? data['detail'] : null;
      if (d is! Map || !truthy(d)) return null;
      return Book.fromJson(Map<String, dynamic>.from(d));
    } catch (_) {
      return null;
    }
  }

  // ------------------------------------------------------------------ 控制
  Future<OfflineItem?> start(String bookId) async {
    if (!RegExp(r'^\d+$').hasMatch(bookId)) throw StateError('书籍 id 不合法：$bookId');
    if (_running.contains(bookId)) return of(bookId);
    _pause[bookId] = false;
    _deleted[bookId] = false;
    _running.add(bookId);

    final web = WebApi.instance;
    var detail = await web.getBookDetail(bookId);
    var list = await web.getChapters(bookId);
    if (list.isEmpty) {
      list = catalog(bookId) ?? const [];
      detail ??= this.detail(bookId);
      if (list.isEmpty) {
        _running.remove(bookId);
        throw StateError('取不到目录，检查网络后重试');
      }
    }

    final dir = AppPaths.instance.offlineDir(bookId);
    await dir.create(recursive: true);
    await File(_catalogFile(bookId)).writeAsString(jsonEncode({
      'detail': detail?.toJson(),
      'chapters': list.map((e) => e.toJson()).toList(),
    }));

    final item = of(bookId) ?? OfflineItem(bookId: bookId);
    item
      ..title = detail?.title ?? item.title
      ..author = detail?.author ?? item.author
      ..cover = detail?.cover ?? item.cover
      ..state = OfflineState.downloading
      ..total = list.length
      ..failed = 0
      ..error = '';
    // 已存下的章节跳过
    item.done = list.where((c) => _chapterFile(bookId, c.id).existsSync()).length;
    _store(item);
    unawaited(_run(item, list));

    return item;
  }

  Future<void> pause(String bookId) async {
    _pause[bookId] = true;
    final item = of(bookId);
    if (item != null && item.state == OfflineState.downloading && !_running.contains(bookId)) {
      item.state = OfflineState.paused;
      await _store(item);
    }
  }

  Future<void> delete(String bookId) async {
    _deleted[bookId] = true;
    _running.remove(bookId);
    final dir = AppPaths.instance.offlineDir(bookId);
    try {
      if (dir.existsSync()) await dir.delete(recursive: true);
    } catch (_) {}
    items.removeWhere((e) => e.bookId == bookId);
    _byId.remove(bookId);
    notifyListeners();
  }

  Future<void> _store(OfflineItem item) async {
    item.updatedAt = DateTime.now().millisecondsSinceEpoch;
    _byId[item.bookId] = item;
    final index = items.indexWhere((e) => e.bookId == item.bookId);
    if (index >= 0) {
      items[index] = item;
    } else {
      items.insert(0, item);
    }
    await JsonStore.write(_metaFile(item.bookId), item.toJson());
    notifyListeners();
  }

  // ------------------------------------------------------------------ 下载循环
  Future<void> _run(OfflineItem item, List<Chapter> catalog) async {
    final bookId = item.bookId;
    var errors = 0;

    try {
      final pending = <Chapter>[];
      for (final ch in catalog) {
        if (_chapterFile(bookId, ch.id).existsSync()) continue;
        // 阅读时缓存过的章节直接搬过来，省一次请求
        final cached = ChapterRepository.instance.hasLocal(ch.id) ? await ChapterRepository.instance.tryGet(ch.id) : null;
        if (cached != null) {
          await _writeChapter(bookId, ch.id, cached);
          item.done++;
        } else {
          pending.add(ch);
        }
      }
      await _store(item);

      // 按窗口推进：一次提交 _waves 批，全部回来再写盘、报进度。
      // 写盘仍是串行的（保证 meta.json 不被并发写坏），但网络请求是并行的。
      var index = 0;
      while (index < pending.length) {
        if (_pause[bookId] == true || _deleted[bookId] == true) break;

        final wave = <List<Chapter>>[];
        for (var k = 0; k < _waves && index < pending.length; k++) {
          final end = index + _batch < pending.length ? index + _batch : pending.length;
          wave.add(pending.sublist(index, end));
          index = end;
        }

        final results = await Future.wait([
          for (final batch in wave)
            ChapterRepository.instance
                .fetchMany(batch.map((e) => e.id).toList(), bookId)
                .catchError((Object _) => <String, ChapterContent>{}),
        ]);

        var waveFailed = 0;
        for (var w = 0; w < wave.length; w++) {
          final got = results[w];
          for (final ch in wave[w]) {
            final data = got[ch.id];
            if (data == null) {
              item.failed++;
              waveFailed++;
            } else {
              await _writeChapter(bookId, ch.id, data);
              item.done++;
            }
          }
        }

        if (waveFailed > 0) {
          errors++;
          if (errors >= _maxErrors) {
            item
              ..state = OfflineState.error
              ..error = '连续 ${_maxErrors} 批没有取到正文，可能被限流，稍后再试';
            await _store(item);
            return;
          }
          await Future<void>.delayed(const Duration(milliseconds: 800));
        } else {
          errors = 0;
        }
        await _store(item);
      }

      if (_deleted[bookId] == true) return;
      if (_pause[bookId] == true) {
        item.state = OfflineState.paused;
      } else {
        item.state = OfflineState.done;
      }
      await _store(item);
    } finally {
      _running.remove(bookId);
    }
  }

  Future<void> _writeChapter(String bookId, String itemId, ChapterContent data) async {
    if (_deleted[bookId] == true) return;
    final f = _chapterFile(bookId, itemId);
    try {
      await f.parent.create(recursive: true);
      await f.writeAsString(jsonEncode(data.toJson()));
    } catch (_) {}
  }

  /// 已下载的章节数（给书架上的角标用）
  int downloadedChapters(String bookId) {
    final dir = AppPaths.instance.offlineChaptersDir(bookId);
    try {
      if (!dir.existsSync()) return 0;
      return dir.listSync().whereType<File>().where((f) => f.path.endsWith('.json')).length;
    } catch (_) {
      return 0;
    }
  }
}
