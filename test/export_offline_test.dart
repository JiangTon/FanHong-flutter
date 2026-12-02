import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fanqie_story/core/storage/paths.dart';
import 'package:fanqie_story/data/models/book.dart';
import 'package:fanqie_story/data/models/library.dart';
import 'package:fanqie_story/data/repositories/offline_repository.dart';
import 'package:fanqie_story/data/services/backup_service.dart';
import 'package:fanqie_story/data/services/export_service.dart';

void main() {
  late Directory dir;
  const book = Book(id: '123456', title: '测试之书', author: '测试作者', description: '一本用来测试导出的小说。');

  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('fanqie_export_');
    await AppPaths.forTesting(dir);
  });

  tearDownAll(() async {
    try {
      await dir.delete(recursive: true);
    } catch (_) {}
  });

  List<Chapter> chaptersOf(int n) => [
        for (var i = 0; i < n; i++)
          Chapter(id: '9000$i', title: '第${i + 1}章 测试', bookId: book.id, index: i),
      ];

  /// 把正文写进缓存目录，导出时就不会走网络
  Future<void> seedCache(List<Chapter> chapters) async {
    for (final ch in chapters) {
      final file = File('${AppPaths.instance.chapterCacheDir.path}${Platform.pathSeparator}${ch.id}.json');
      await file.parent.create(recursive: true);
      await file.writeAsString(jsonEncode({
        'content': '${ch.title}的正文第一段。\n第二段带 <尖括号> 与 & 符号。',
        'paraIdx': [0, 1],
      }));
    }
  }

  test('TXT 导出：书名、章节标题与正文齐全', () async {
    final chapters = chaptersOf(3);
    await seedCache(chapters);
    final result = await ExportService.export(
      book: book,
      chapters: chapters,
      targetDir: AppPaths.instance.exportsDir,
      epub: false,
    );
    final text = await result.file.readAsString();
    expect(result.chapters, 3);
    expect(result.missing, 0);
    expect(text, contains('测试之书'));
    expect(text, contains('作者：测试作者'));
    expect(text, contains('第1章 测试'));
    expect(text, contains('第一段'));
    expect(result.file.path.endsWith('.txt'), isTrue);
  });

  test('EPUB 导出：mimetype 首个且不压缩，OPF 与章节齐全', () async {
    final chapters = chaptersOf(2);
    await seedCache(chapters);
    final result = await ExportService.export(
      book: book,
      chapters: chapters,
      targetDir: AppPaths.instance.exportsDir,
      epub: true,
    );
    final archive = ZipDecoder().decodeBytes(await result.file.readAsBytes());
    expect(archive.files.first.name, 'mimetype');
    expect(archive.files.first.compress, isFalse);
    expect(utf8.decode(archive.files.first.content as List<int>), 'application/epub+zip');

    final names = archive.files.map((f) => f.name).toList();
    expect(names, contains('META-INF/container.xml'));
    expect(names, contains('OEBPS/content.opf'));
    expect(names, contains('OEBPS/toc.ncx'));
    expect(names.where((n) => n.startsWith('OEBPS/text/chapter_')).length, 2);

    final opf = utf8.decode(archive.files.firstWhere((f) => f.name == 'OEBPS/content.opf').content as List<int>);
    expect(opf, contains('<dc:title>测试之书</dc:title>'));
    final chapter = utf8.decode(
        archive.files.firstWhere((f) => f.name == 'OEBPS/text/chapter_0.xhtml').content as List<int>);
    // 正文里的尖括号与 & 必须转义，否则 EPUB 解析失败
    expect(chapter, contains('&lt;尖括号&gt;'));
    expect(chapter, contains('&amp;'));
  });

  test('离线目录与正文：断网时从 offline 目录读取', () async {
    final offline = OfflineRepository.instance;
    final bookId = '778899';
    final bookDir = AppPaths.instance.offlineDir(bookId);
    await bookDir.create(recursive: true);
    await File('${bookDir.path}${Platform.pathSeparator}catalog.json').writeAsString(jsonEncode({
      'detail': book.toJson(),
      'chapters': [for (final c in chaptersOf(2)) c.toJson()],
    }));
    final chDir = AppPaths.instance.offlineChaptersDir(bookId);
    await chDir.create(recursive: true);
    await File('${chDir.path}${Platform.pathSeparator}90000.json').writeAsString(jsonEncode({
      'content': '离线正文',
      'paraIdx': [0],
    }));
    await File('${bookDir.path}${Platform.pathSeparator}meta.json').writeAsString(jsonEncode(
      OfflineItem(bookId: bookId, title: '测试之书', state: OfflineState.done, total: 2, done: 1).toJson(),
    ));

    await offline.refresh();
    expect(offline.of(bookId), isNotNull);
    expect(offline.catalog(bookId)?.length, 2);
    expect(offline.detail(bookId)?.title, '测试之书');
    expect(offline.has('90000'), isTrue);
    expect(offline.read('90000')?.content, '离线正文');
    expect(offline.downloadedChapters(bookId), 1);
  });

  test('备份与恢复：书架数据可回灌', () async {
    final shelfFile = File(AppPaths.instance.dataFile('bookshelf.json'));
    final payload = [
      BookshelfItem(book: book, addedAt: '2026-01-01T00:00:00Z', updatedAt: '2026-01-02T00:00:00Z').toJson()
    ];
    await shelfFile.writeAsString(jsonEncode(payload));

    final backup = await BackupService.createLocalBackup();
    expect(backup.existsSync(), isTrue);
    await shelfFile.delete();
    expect(shelfFile.existsSync(), isFalse);

    final restored = await BackupService.restoreLocalBackup(backup);
    expect(restored, greaterThan(0));
    expect(shelfFile.existsSync(), isTrue);
    final data = jsonDecode(await shelfFile.readAsString()) as List;
    expect(data.first['book']['title'], '测试之书');
  });
}
