/// 导出 TXT / EPUB：把整本正文（含已缓存与已离线的章节）写成标准电子书。
library;

import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';

import '../models/book.dart';
import '../repositories/chapter_repository.dart';

class ExportResult {
  ExportResult({required this.file, required this.chapters, required this.missing});
  final File file;
  final int chapters;
  final int missing;
}

class ExportService {
  ExportService._();

  static Future<ExportResult> export({
    required Book book,
    required List<Chapter> chapters,
    required Directory targetDir,
    required bool epub,
    void Function(int done, int total)? onProgress,
    bool Function()? isCancelled,
    String? targetPath,
  }) async {
    await targetDir.create(recursive: true);
    final safe = _safeName('${book.title}${book.author.isNotEmpty ? ' - ${book.author}' : ''}');
    final file = File(targetPath ?? '${targetDir.path}${Platform.pathSeparator}$safe.${epub ? 'epub' : 'txt'}');
    await file.parent.create(recursive: true);

    final contents = <String, ChapterContent>{};
    var missing = 0;
    const chunk = 8;
    for (var i = 0; i < chapters.length; i += chunk) {
      if (isCancelled?.call() == true) throw StateError('已取消');
      final batch = chapters.skip(i).take(chunk).toList();
      final got = await ChapterRepository.instance.fetchMany(batch.map((e) => e.id).toList(), book.id);
      for (final ch in batch) {
        final data = got[ch.id];
        if (data == null || data.content.trim().isEmpty) {
          missing++;
        } else {
          contents[ch.id] = data;
        }
      }
      onProgress?.call((i + batch.length).clamp(0, chapters.length), chapters.length);
    }

    if (epub) {
      await _writeEpub(file, book, chapters, contents);
    } else {
      await _writeTxt(file, book, chapters, contents, missing);
    }
    return ExportResult(file: file, chapters: contents.length, missing: missing);
  }

  static String _safeName(String name) {
    final cleaned = name.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), '_').trim();
    return cleaned.isEmpty ? '未命名' : (cleaned.length > 80 ? cleaned.substring(0, 80) : cleaned);
  }

  static Future<void> _writeTxt(
    File file,
    Book book,
    List<Chapter> chapters,
    Map<String, ChapterContent> contents,
    int missing,
  ) async {
    final sb = StringBuffer()
      ..writeln(book.title)
      ..writeln(book.author.isEmpty ? '' : '作者：${book.author}')
      ..writeln(book.description.isEmpty ? '' : book.description)
      ..writeln()
      ..writeln('=' * 40)
      ..writeln();
    for (final ch in chapters) {
      final data = contents[ch.id];
      if (data == null) continue;
      sb
        ..writeln(ch.title)
        ..writeln();
      for (final line in data.content.split('\n')) {
        final t = line.trim();
        if (t.isEmpty) continue;
        sb.writeln('　　$t');
      }
      sb.writeln();
    }
    if (missing > 0) {
      sb
        ..writeln('（$missing 章未能获取正文，多为未购买的付费章节）')
        ..writeln();
    }
    await file.writeAsString(sb.toString(), encoding: utf8);
  }

  static Future<void> _writeEpub(
    File file,
    Book book,
    List<Chapter> chapters,
    Map<String, ChapterContent> contents,
  ) async {
    final included = chapters.where((c) => contents.containsKey(c.id)).toList();
    final uuid = 'urn:uuid:fanqie-${book.id}-${DateTime.now().millisecondsSinceEpoch}';
    final archive = Archive();

    void add(String name, String text, {bool compress = true}) {
      final bytes = utf8.encode(text);
      final f = ArchiveFile(name, bytes.length, bytes);
      if (!compress) f.compress = false;
      archive.addFile(f);
    }

    // mimetype 必须第一个文件且不压缩
    add('mimetype', 'application/epub+zip', compress: false);
    add('META-INF/container.xml', '''<?xml version="1.0" encoding="UTF-8"?>
<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
  <rootfiles>
    <rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>
  </rootfiles>
</container>''');

    add('OEBPS/style.css', '''
body { font-family: "Songti SC", "SimSun", serif; line-height: 1.8; margin: 1.6em; }
h1 { font-size: 1.3em; margin: 1.2em 0 1em; }
p { text-indent: 2em; margin: 0.55em 0; text-align: justify; }
.meta { color: #666; font-size: 0.9em; text-indent: 0; }
''');

    final manifest = StringBuffer();
    final spine = StringBuffer();
    final navPoints = StringBuffer();

    for (var i = 0; i < included.length; i++) {
      final ch = included[i];
      final data = contents[ch.id]!;
      final paragraphs = data.content
          .split('\n')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .map((e) => '<p>${_escape(e)}</p>')
          .join('\n');
      add('OEBPS/text/chapter_$i.xhtml', '''<?xml version="1.0" encoding="UTF-8"?>
<html xmlns="http://www.w3.org/1999/xhtml" xml:lang="zh-CN">
<head><meta charset="utf-8"/><title>${_escape(ch.title)}</title>
<link rel="stylesheet" type="text/css" href="../style.css"/></head>
<body><h1>${_escape(ch.title)}</h1>
$paragraphs
</body></html>''');
      manifest.writeln(
          '    <item id="chap$i" href="text/chapter_$i.xhtml" media-type="application/xhtml+xml"/>');
      spine.writeln('    <itemref idref="chap$i"/>');
      navPoints.writeln('''    <navPoint id="nav$i" playOrder="${i + 1}">
      <navLabel><text>${_escape(ch.title)}</text></navLabel>
      <content src="text/chapter_$i.xhtml"/>
    </navPoint>''');
    }

    add('OEBPS/content.opf', '''<?xml version="1.0" encoding="UTF-8"?>
<package xmlns="http://www.idpf.org/2007/opf" version="2.0" unique-identifier="bookid">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
    <dc:title>${_escape(book.title)}</dc:title>
    <dc:creator>${_escape(book.author)}</dc:creator>
    <dc:language>zh-CN</dc:language>
    <dc:identifier id="bookid">$uuid</dc:identifier>
    <dc:description>${_escape(book.description)}</dc:description>
  </metadata>
  <manifest>
    <item id="ncx" href="toc.ncx" media-type="application/x-dtbncx+xml"/>
    <item id="css" href="style.css" media-type="text/css"/>
$manifest  </manifest>
  <spine toc="ncx">
$spine  </spine>
</package>''');

    add('OEBPS/toc.ncx', '''<?xml version="1.0" encoding="UTF-8"?>
<ncx xmlns="http://www.daisy.org/z3986/2005/ncx/" version="2005-1">
  <head><meta name="dtb:uid" content="$uuid"/></head>
  <docTitle><text>${_escape(book.title)}</text></docTitle>
  <navMap>
$navPoints  </navMap>
</ncx>''');

    final bytes = ZipEncoder().encode(archive) ?? const <int>[];
    await file.writeAsBytes(bytes, flush: true);
  }

  static String _escape(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');
}
