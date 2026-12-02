import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fanqie_story/core/storage/paths.dart';
import 'package:fanqie_story/data/models/book.dart';
import 'package:fanqie_story/data/models/library.dart';
import 'package:fanqie_story/data/repositories/chapter_repository.dart';
import 'package:fanqie_story/data/repositories/local_library.dart';
import 'package:fanqie_story/features/reader/paged_view.dart';
import 'package:flutter/material.dart';

void main() {
  late Directory dir;

  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('fanqie_test_');
    await AppPaths.forTesting(dir);
  });

  tearDownAll(() async {
    try {
      await dir.delete(recursive: true);
    } catch (_) {}
  });

  test('正文解析：p 标签与 idx 对齐', () {
    const xhtml = '''
<html><head><style>p{}</style></head><body>
<h1>第一章 风起</h1>
<p idx="1">　　第一段。</p>
<p idx="2"></p>
<p idx="3">第二段，带 &amp; 转义。</p>
</body></html>''';
    final data = parseChapter(xhtml);
    expect(data.content.split('\n'), ['第一段。', '第二段，带 & 转义。']);
    expect(data.paraIdx, [1, 3]);
  });

  test('异常标记不会让整章解析失败', () {
    // 未闭合的 style / p、残缺尖括号都应退回朴素解析而不是抛异常
    expect(() => parseChapter('<style>未闭合'), returnsNormally);
    expect(parseChapter('普通文本没有标签').content, '普通文本没有标签');
    final broken = parseChapter('<p>第一段<br>第二段<p idx="2">第三段');
    expect(broken.content, contains('第一段'));
    expect(broken.content, contains('第三段'));
  });

  test('章节按行拆段，保留原始行号', () {
    final paras = splitParagraphs('第一行\n\n  第二行  \n第三行');
    expect(paras.map((e) => e.text).toList(), ['第一行', '第二行', '第三行']);
    expect(paras.map((e) => e.line).toList(), [0, 2, 3]);
  });

  test('翻页分页：所有段落都被保留且顺序不变', () {
    final content = List.generate(120, (i) => '这是第 $i 段正文，用来测试分页不会丢字。').join('\n');
    const settings = ReaderSettings(fontSize: 18, lineHeight: 1.8, pageWidth: 720);
    final pages = paginate(
      content: content,
      settings: settings,
      style: const TextStyle(fontSize: 18, height: 1.8),
      maxWidth: 620,
      maxHeight: 640,
      title: '第一章',
    );
    expect(pages.length, greaterThan(1));
    final joined = pages.expand((p) => p.paragraphs).map((p) => p.text).join();
    expect(joined.replaceAll('　　', ''), content.replaceAll('\n', ''));
  });

  test('本地 TXT 导入：按「第 x 章」分章', () async {
    final file = File('${dir.path}${Platform.pathSeparator}测试书.txt');
    await file.writeAsString('测试书\n作者：某人\n\n第一章 开始\n正文一\n\n第二章 继续\n正文二\n');
    final book = await LocalLibrary.instance.importFile(file);
    expect(book.book.title, '测试书');
    expect(book.chapters.length, 2);
    expect(book.chapters.first.title.contains('第一章'), isTrue);
    expect(book.chapters.last.content, '正文二');

    final chapters = LocalLibrary.instance.chaptersOf(book.book.id);
    expect(chapters.length, 2);
    final content = LocalLibrary.instance.readChapter(chapters.first.id);
    expect(content?.content, '正文一');
  });
}
