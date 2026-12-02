/// 正文仓库：解析、内存 + 磁盘缓存、离线优先、预取。
///
/// App 接口两次请求之间要隔 6 秒，所以没缓存的章节顺带把后面几章一起取回来，
/// 阅读页和离线下载共用一条队列（[lane]），避免同时发请求互相挤。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../core/net/http.dart';
import '../../core/storage/paths.dart';
import '../models/book.dart';
import '../sources/fanqie/app_api.dart';
import '../sources/fanqie/web_api.dart';

/// 一次请求顺带取后面几章（接口单次最多 30 章）
const int prefetchCount = 3;
const int _memSize = 50;
const int _diskSize = 2000;

class ChapterRepository {
  ChapterRepository._();

  static final ChapterRepository instance = ChapterRepository._();

  final Map<String, ChapterContent> _mem = {};
  final List<String> _memOrder = [];
  final Map<String, List<String>> _bookChapters = {};

  /// 正文通道：阅读与下载排队，6 秒间隔只认最后一次请求
  final _Lane _lane = _Lane();

  /// 进行中的请求，同一章不会重复发
  final Map<String, Future<ChapterContent>> _inflight = {};

  /// 离线正文（由 OfflineRepository 注入，避免循环依赖）
  ChapterContent? Function(String itemId)? offlineReader;

  /// 本地导入的书（TXT / EPUB）
  ChapterContent? Function(String itemId)? localReader;

  bool Function(String itemId)? offlineHas;

  void registerBook(String bookId, List<String> chapterIds) {
    _bookChapters[bookId] = chapterIds;
  }

  String _bookOf(String itemId) {
    for (final e in _bookChapters.entries) {
      if (e.value.contains(itemId)) return e.key;
    }
    return '';
  }

  File _cacheFile(String id) => File('${AppPaths.instance.chapterCacheDir.path}${Platform.pathSeparator}$id.json');

  ChapterContent? _memGet(String id) {
    final hit = _mem[id];
    if (hit == null) return null;
    _memOrder.remove(id);
    _memOrder.add(id);
    return hit;
  }

  void _remember(String id, ChapterContent data) {
    _memOrder.remove(id);
    _memOrder.add(id);
    _mem[id] = data;
    while (_memOrder.length > _memSize) {
      final old = _memOrder.removeAt(0);
      _mem.remove(old);
    }
  }

  ChapterContent? _readCacheFile(String id) {
    try {
      final f = _cacheFile(id);
      if (!f.existsSync()) return null;
      final decoded = jsonDecode(f.readAsStringSync());
      return decoded is Map ? ChapterContent.fromJson(Map<String, dynamic>.from(decoded)) : null;
    } catch (_) {
      return null;
    }
  }

  void _writeCacheFile(String id, ChapterContent data) {
    _remember(id, data);
    try {
      final f = _cacheFile(id);
      f.parent.createSync(recursive: true);
      f.writeAsStringSync(jsonEncode(data.toJson()));
    } catch (_) {}
  }

  ChapterContent? _cached(String id) {
    final mem = _memGet(id);
    if (mem != null) return mem;
    final local = offlineReader?.call(id) ?? localReader?.call(id);
    final data = local ?? _readCacheFile(id);
    if (data != null) _remember(id, data);
    return data;
  }

  bool hasLocal(String id) => _cached(id) != null;

  /// 取一章正文：缓存 → 离线 → 网络；拿不到时抛 [HttpError]
  Future<ChapterContent> get(String itemId) async {
    final hit = _cached(itemId);
    if (hit != null) return hit;
    final running = _inflight[itemId];
    if (running != null) return running;

    final future = _lane.run(() async {
      final cachedNow = _cached(itemId);
      if (cachedNow != null) return cachedNow;
      final bookId = _bookOf(itemId);
      try {
        final got = await AppApi.instance.fetchChapters([itemId], bookId, maxRounds: 2);
        final raw = got[itemId];
        if (raw != null) {
          final data = parseChapter(raw);
          if (!data.isEmpty) {
            _writeCacheFile(itemId, data);
            _prefetchAfter(itemId, bookId);
            return data;
          }
        }
        throw HttpError('该章节未能获取正文');
      } catch (e) {
        // App 接口失败（未登录 / 付费章 / 设备被限）时回退网页接口
        final web = await WebApi.instance.getChapterContent(itemId);
        if (!web.isEmpty) {
          _writeCacheFile(itemId, web);
          return web;
        }
        throw HttpError(e is HttpError ? e.message : '正文加载失败：$e');
      }
    });
    _inflight[itemId] = future;
    try {
      return await future;
    } finally {
      _inflight.remove(itemId);
    }
  }

  /// 只取正文，不抛错（预取、下载用）
  Future<ChapterContent?> tryGet(String itemId) async {
    try {
      return await get(itemId);
    } catch (_) {
      return null;
    }
  }

  void _prefetchAfter(String itemId, String bookId) {
    if (bookId.isEmpty) return;
    final ids = _bookChapters[bookId];
    if (ids == null) return;
    final i = ids.indexOf(itemId);
    if (i < 0) return;
    final next = ids
        .skip(i + 1)
        .take(prefetchCount)
        .where((id) => _cached(id) == null && !_inflight.containsKey(id))
        .toList();
    if (next.isEmpty) return;
    // 后面几章合成一次批量请求（接口单次可带 30 章），后台低优先级排队
    unawaited(Future<void>.delayed(
      const Duration(milliseconds: 200),
      () => fetchMany(next, bookId, singleRound: true),
    ));
  }

  /// 批量取（离线下载 / 导出）：走一次批量接口，拿不到的返回空
  Future<Map<String, ChapterContent>> fetchMany(List<String> ids, String bookId, {bool singleRound = false}) async {
    final out = <String, ChapterContent>{};
    final pending = <String>[];
    for (final id in ids) {
      final hit = _cached(id);
      if (hit != null) {
        out[id] = hit;
      } else {
        pending.add(id);
      }
    }
    if (pending.isEmpty) return out;

    for (var i = 0; i < pending.length; i += 5) {
      final batch = pending.skip(i).take(5).toList();
      final got = await _lane.run(() async {
        try {
          return await AppApi.instance.fetchChapters(batch, bookId, maxRounds: singleRound ? 1 : 2);
        } catch (_) {
          return <String, String>{};
        }
      }, lowPriority: true);
      for (final id in batch) {
        final text = got[id];
        if (text == null) continue;
        final data = parseChapter(text);
        if (data.isEmpty) continue;
        _writeCacheFile(id, data);
        out[id] = data;
      }
    }
    return out;
  }

  /// 清理磁盘缓存：超出上限删最旧的。不碰 offline 目录
  Future<void> prune() async {
    try {
      final dir = AppPaths.instance.chapterCacheDir;
      if (!dir.existsSync()) return;
      final files = dir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.json'))
          .map((f) => (f.statSync().modified, f))
          .toList()
        ..sort((a, b) => a.$1.compareTo(b.$1));
      if (files.length <= _diskSize) return;
      for (final e in files.take(files.length - _diskSize)) {
        try {
          e.$2.deleteSync();
        } catch (_) {}
      }
    } catch (_) {}
  }
}

/// 串行 + 节流的执行通道。前台（阅读）插到后台（预取 / 下载）前面，
/// 接口的 6 秒间隔仍然只按最后一次请求计。
class _Lane {
  final List<_LaneTask> _queue = [];
  bool _busy = false;
  DateTime? _last;

  Future<T> run<T>(Future<T> Function() action, {bool lowPriority = false}) {
    final task = _LaneTask(() async => action(), lowPriority);
    if (lowPriority) {
      _queue.add(task);
    } else {
      var index = _queue.length;
      for (var i = 0; i < _queue.length; i++) {
        if (_queue[i].lowPriority) {
          index = i;
          break;
        }
      }
      _queue.insert(index, task);
    }
    _pump();
    return task.result.then((value) => value as T);
  }

  Future<void> _pump() async {
    if (_busy) return;
    _busy = true;
    while (_queue.isNotEmpty) {
      final task = _queue.removeAt(0);
      final last = _last;
      if (last != null) {
        final wait = const Duration(seconds: 6) - DateTime.now().difference(last);
        if (wait > Duration.zero) await Future<void>.delayed(wait);
      }
      try {
        task.complete(await task.action());
      } catch (e, st) {
        task.fail(e, st);
      } finally {
        _last = DateTime.now();
      }
    }
    _busy = false;
  }
}

class _LaneTask {
  _LaneTask(this.action, this.lowPriority);

  final dynamic Function() action;
  final bool lowPriority;
  final Completer<dynamic> _completer = Completer<dynamic>();

  void complete(dynamic value) => _completer.complete(value);

  void fail(Object error, StackTrace st) => _completer.completeError(error, st);

  Future<dynamic> get result => _completer.future;
}

// ------------------------------------------------------------------ 正文解析
/// 逐字符去标签，不依赖正则：任何残缺/异常标记都不会抛异常
String _plainText(String html) {
  final out = StringBuffer();
  var inTag = false;
  for (final rune in html.runes) {
    if (rune == 0x3C) {
      inTag = true;
    } else if (rune == 0x3E) {
      inTag = false;
    } else if (!inTag) {
      out.writeCharCode(rune);
    }
  }
  final lines = out
      .toString()
      .split('\n')
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();
  return lines.join('\n');
}

String _cleanFragment(String fragment) {
  var text = fragment.replaceAll(RegExp(r'<[^>]+>'), '');
  text = text
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&#x27;', "'")
      .replaceAll('&nbsp;', ' ');
  text = text.replaceAll('\u200b', '').replaceAll('\ufeff', '').replaceAll('\u3000', ' ');
  return text.replaceAll(RegExp(r'[ \t\r\x0c\x0b\u00a0]+'), ' ').trim();
}

/// 解析 App 接口返回的章节 xhtml：h1 是标题，p[idx] 是正文段落（idx 供段评定位）。
///
/// 解析失败不能把整章判死：正则遇到异常标记时退回「逐字符去标签」的朴素解析，
/// 宁可少一点排版信息，也要让用户读到正文。
ChapterContent parseChapter(String xhtml) {
  if (xhtml.trimLeft().startsWith('{')) {
    final images = parseComicImages(xhtml);
    if (images != null) return ChapterContent(images: images);
  }
  try {
    return _parseMarkup(xhtml);
  } catch (_) {
    return ChapterContent(content: _plainText(xhtml));
  }
}

ChapterContent _parseMarkup(String xhtml) {
  var html = xhtml.replaceAll(RegExp(r'<style[^>]*>.*?</style>', caseSensitive: false, dotAll: true), '');
  final paragraphs = <String>[];
  final idx = <int>[];
  final pRe = RegExp(r'<p(\s[^>]*)?>(.*?)</p>', caseSensitive: false, dotAll: true);
  final idxRe = RegExp(r'\sidx="(\d+)"');
  for (final m in pRe.allMatches(html)) {
    final text = _cleanFragment(m.group(2) ?? '');
    if (text.isEmpty) continue;
    final attr = m.group(1) ?? '';
    final idm = idxRe.firstMatch(attr);
    paragraphs.add(text);
    idx.add(idm == null ? -1 : int.tryParse(idm.group(1)!) ?? -1);
  }
  if (paragraphs.isEmpty) {
    final blkRe = RegExp(r'<blk(?:\s[^>]*)?>(.*?)</blk>', caseSensitive: false, dotAll: true);
    for (final m in blkRe.allMatches(html)) {
      final text = _cleanFragment(m.group(1) ?? '');
      if (text.isNotEmpty) {
        paragraphs.add(text);
        idx.add(-1);
      }
    }
  }
  // 既没有 p 也没有 blk（接口偶尔直接给纯文本或陌生标记）：按行取正文，
  // 跳过与章标题重复的那一行
  if (paragraphs.isEmpty) {
    final title = RegExp(r'<h1[^>]*>(.*?)</h1>', caseSensitive: false, dotAll: true)
        .firstMatch(html)
        ?.group(1);
    final heading = title == null ? '' : _cleanFragment(title);
    for (final line in _plainText(html).split('\n')) {
      if (line.isEmpty || line == heading) continue;
      paragraphs.add(line);
      idx.add(-1);
    }
  }
  return ChapterContent(content: paragraphs.join('\n'), paraIdx: idx);
}
