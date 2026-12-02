/// 本地书库：导入 TXT / EPUB，存成与离线书相同的结构，断网也能读。
library;

import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import '../../core/jsons.dart';
import '../../core/storage/paths.dart';
import '../models/book.dart';

class LocalChapter {
  LocalChapter({required this.id, required this.title, required this.content});
  final String id;
  final String title;
  final String content;
}

class LocalBook {
  LocalBook({required this.book, required this.chapters});
  final Book book;
  final List<LocalChapter> chapters;
}

class LocalLibrary {
  LocalLibrary._();

  static final LocalLibrary instance = LocalLibrary._();

  final Map<String, LocalBook> _cache = {};

  String _dir(String id) => '${AppPaths.instance.importsDir.path}${Platform.pathSeparator}$id';

  /// 已导入的书（用于书架恢复与阅读）
  List<LocalBook> all() => _cache.values.toList();

  Future<List<LocalBook>> loadAll() async {
    final root = AppPaths.instance.importsDir;
    if (!root.existsSync()) return [];
    for (final dir in root.listSync().whereType<Directory>()) {
      final book = await _read(dir.path);
      if (book != null) _cache[book.book.id] = book;
    }
    return _cache.values.toList();
  }

  LocalBook? of(String bookId) => _cache[bookId];

  ChapterContent? readChapter(String chapterId) {
    for (final book in _cache.values) {
      for (final ch in book.chapters) {
        if (ch.id == chapterId) return ChapterContent(content: ch.content);
      }
    }
    return null;
  }

  Future<LocalBook?> _read(String dir) async {
    try {
      final metaFile = File('$dir${Platform.pathSeparator}book.json');
      if (!metaFile.existsSync()) return null;
      final meta = jsonDecode(await metaFile.readAsString());
      if (meta is! Map) return null;
      final chapters = <LocalChapter>[];
      final chDir = Directory('$dir${Platform.pathSeparator}chapters');
      if (chDir.existsSync()) {
        final files = chDir.listSync().whereType<File>().where((f) => f.path.endsWith('.json')).toList()
          ..sort((a, b) => a.path.compareTo(b.path));
        for (final f in files) {
          final data = jsonDecode(await f.readAsString());
          if (data is Map) {
            chapters.add(LocalChapter(
              id: strOf(data['id']),
              title: strOf(data['title']),
              content: strOf(data['content']),
            ));
          }
        }
      }
      return LocalBook(book: Book.fromJson(Map<String, dynamic>.from(meta)), chapters: chapters);
    } catch (_) {
      return null;
    }
  }

  // ------------------------------------------------------------------ 导入
  /// 导入本地文件，返回书籍信息；[onProgress] 用于展示解析进度
  Future<LocalBook> importFile(File file, {void Function(String message)? onProgress}) async {
    final lower = file.path.toLowerCase();
    LocalBook parsed;
    if (lower.endsWith('.epub')) {
      onProgress?.call('正在解析 EPUB…');
      parsed = await _parseEpub(file);
    } else {
      onProgress?.call('正在读取 TXT…');
      parsed = await _parseTxt(file);
    }
    await _persist(parsed);
    _cache[parsed.book.id] = parsed;
    return parsed;
  }

  Future<LocalBook> _parseTxt(File file) async {
    final bytes = await file.readAsBytes();
    var text = _decodeText(bytes);
    text = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final name = file.uri.pathSegments.last.replaceAll(RegExp(r'\.txt$', caseSensitive: false), '');
    final chapters = _splitByChapter(text, name);
    final id = 'local_${DateTime.now().millisecondsSinceEpoch}';
    return LocalBook(
      book: Book(
        id: id,
        title: _guessTitle(text, name),
        author: '本地导入',
        description: '从 ${file.uri.pathSegments.last} 导入，共 ${chapters.length} 章',
        status: '已完结',
      ),
      chapters: [
        for (var i = 0; i < chapters.length; i++)
          LocalChapter(
            id: '${id}_$i',
            title: chapters[i].$1,
            content: chapters[i].$2,
          ),
      ],
    );
  }

  String _decodeText(List<int> bytes) {
    // 优先 UTF-8；失败按 GBK 不可用时退回 latin1，再不行就按有损 UTF-8
    try {
      return utf8.decode(bytes);
    } catch (_) {
      try {
        return utf8.decode(bytes, allowMalformed: true);
      } catch (_) {
        return latin1.decode(bytes, allowInvalid: true);
      }
    }
  }

  String _guessTitle(String text, String fallback) {
    for (final line in text.split('\n').take(30)) {
      final t = line.trim();
      if (t.isEmpty) continue;
      if (t.length <= 30 && !t.startsWith('第')) return t;
    }
    return fallback;
  }

  static final RegExp _chapterRe = RegExp(
    r'^\s*(第[0-9零一二三四五六七八九十百千万两]+[章节回卷][^\n]{0,40}|Chapter\s+\d+[^\n]{0,40})\s*$',
    multiLine: true,
  );

  List<(String, String)> _splitByChapter(String text, String fallbackName) {
    final matches = _chapterRe.allMatches(text).toList();
    if (matches.isEmpty) {
      final trimmed = text.trim();
      return [(fallbackName, trimmed)];
    }
    final out = <(String, String)>[];
    // 第一章标题之前的内容作为「前言」
    final head = text.substring(0, matches.first.start).trim();
    if (head.length > 50) out.add(('前言', head));
    for (var i = 0; i < matches.length; i++) {
      final start = matches[i].end;
      final end = i + 1 < matches.length ? matches[i + 1].start : text.length;
      final title = matches[i].group(0)!.trim();
      final body = text.substring(start, end).trim();
      if (body.isEmpty && title.isEmpty) continue;
      out.add((title, body));
    }
    return out;
  }

  Future<LocalBook> _parseEpub(File file) async {
    final bytes = await file.readAsBytes();
    final archive = ZipDecoder().decodeBytes(bytes);
    String? opfPath;
    final container = archive.files.firstWhere(
      (f) => f.name == 'META-INF/container.xml',
      orElse: () => ArchiveFile('', 0, <int>[]),
    );
    if (container.size > 0) {
      try {
        final doc = XmlDocument.parse(utf8.decode(container.content as List<int>));
        opfPath = doc.findAllElements('rootfile').first.getAttribute('full-path');
      } catch (_) {}
    }
    opfPath ??= archive.files.firstWhere(
      (f) => f.name.endsWith('.opf'),
      orElse: () => ArchiveFile('', 0, <int>[]),
    ).name;
    if (opfPath.isEmpty) throw StateError('EPUB 缺少 OPF 文件');

    final baseDir = opfPath.contains('/') ? opfPath.substring(0, opfPath.lastIndexOf('/') + 1) : '';
    final opfFile = archive.files.firstWhere((f) => f.name == opfPath);
    final opf = XmlDocument.parse(utf8.decode(opfFile.content as List<int>));
    final title = opf.findAllElements('title').isNotEmpty
        ? opf.findAllElements('title').first.innerText.trim()
        : file.uri.pathSegments.last.replaceAll('.epub', '');
    final author = opf.findAllElements('creator').isNotEmpty
        ? opf.findAllElements('creator').first.innerText.trim()
        : '本地导入';

    final manifest = <String, String>{};
    for (final item in opf.findAllElements('item')) {
      final id = item.getAttribute('id');
      final href = item.getAttribute('href');
      if (id != null && href != null) manifest[id] = href;
    }
    final spine = <String>[];
    for (final itemref in opf.findAllElements('itemref')) {
      final idref = itemref.getAttribute('idref');
      final href = idref == null ? null : manifest[idref];
      if (href != null) spine.add(href);
    }

    final id = 'local_${DateTime.now().millisecondsSinceEpoch}';
    final chapters = <LocalChapter>[];
    for (var i = 0; i < spine.length; i++) {
      final name = Uri.decodeFull('$baseDir${spine[i]}');
      ArchiveFile? entry;
      for (final f in archive.files) {
        if (f.name == name || f.name.endsWith('/${name.split('/').last}')) {
          entry = f;
          break;
        }
      }
      if (entry == null || entry.size == 0) continue;
      final html = utf8.decode(entry.content as List<int>, allowMalformed: true);
      final text = _htmlToText(html);
      if (text.trim().isEmpty) continue;
      final chapterTitle = _extractTitle(html) ?? '第${chapters.length + 1}节';
      chapters.add(LocalChapter(id: '${id}_$i', title: chapterTitle, content: text.trim()));
    }
    if (chapters.isEmpty) throw StateError('EPUB 里没有可读的正文');

    return LocalBook(
      book: Book(
        id: id,
        title: title.isEmpty ? '未命名' : title,
        author: author.isEmpty ? '本地导入' : author,
        description: '从 EPUB 导入，共 ${chapters.length} 节',
        status: '已完结',
      ),
      chapters: chapters,
    );
  }

  String? _extractTitle(String html) {
    final h = RegExp(r'<h[1-3][^>]*>(.*?)</h[1-3]>', dotAll: true, caseSensitive: false).firstMatch(html);
    if (h != null) {
      final t = _stripTags(h.group(1) ?? '');
      if (t.isNotEmpty) return t;
    }
    final titleTag = RegExp(r'<title[^>]*>(.*?)</title>', dotAll: true, caseSensitive: false).firstMatch(html);
    if (titleTag != null) {
      final t = _stripTags(titleTag.group(1) ?? '');
      if (t.isNotEmpty) return t;
    }
    return null;
  }

  String _htmlToText(String html) {
    var s = html.replaceAll(RegExp(r'<(script|style)[^>]*>.*?</\1>', caseSensitive: false, dotAll: true), '');
    s = s.replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n');
    s = s.replaceAll(RegExp(r'</(p|div|h[1-6]|li|tr)>', caseSensitive: false), '\n');
    s = _stripTags(s);
    s = s.replaceAll('&nbsp;', ' ').replaceAll('&amp;', '&').replaceAll('&lt;', '<').replaceAll('&gt;', '>');
    return s.replaceAll(RegExp(r'\n{3,}'), '\n\n');
  }

  String _stripTags(String html) => html.replaceAll(RegExp(r'<[^>]+>'), '');

  Future<void> _persist(LocalBook book) async {
    final dir = Directory(_dir(book.book.id));
    await dir.create(recursive: true);
    await File('${dir.path}${Platform.pathSeparator}book.json').writeAsString(jsonEncode(book.book.toJson()));
    final chDir = Directory('${dir.path}${Platform.pathSeparator}chapters');
    await chDir.create(recursive: true);
    for (var i = 0; i < book.chapters.length; i++) {
      final ch = book.chapters[i];
      await File('${chDir.path}${Platform.pathSeparator}${i.toString().padLeft(4, '0')}.json').writeAsString(jsonEncode({
        'id': ch.id,
        'title': ch.title,
        'content': ch.content,
      }));
    }
  }

  Future<void> delete(String bookId) async {
    _cache.remove(bookId);
    final dir = Directory(_dir(bookId));
    try {
      if (dir.existsSync()) await dir.delete(recursive: true);
    } catch (_) {}
  }

  /// 给阅读页用的章节列表
  List<Chapter> chaptersOf(String bookId) {
    final book = _cache[bookId];
    if (book == null) return const [];
    return [
      for (var i = 0; i < book.chapters.length; i++)
        Chapter(id: book.chapters[i].id, title: book.chapters[i].title, bookId: bookId, index: i),
    ];
  }
}
