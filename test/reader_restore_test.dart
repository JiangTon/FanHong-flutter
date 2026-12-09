/// 阅读页的位置恢复：
/// 1. 有进度时进入要落到上次那一段（不是章首、也不是大致位置）；
/// 2. 进去不动就退出，不能把已存的段号写成 0。
///
/// 之前 `_openChapter` 会先 jumpTo(0)，这一步被 _track 当成「读者在章首」，
/// 退出时 flush 就把 0 写回书架，下次进来只能看到章节开头。
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:fanhong/core/storage/paths.dart';
import 'package:fanhong/data/models/library.dart';
import 'package:fanhong/data/repositories/bookshelf_repository.dart';
import 'package:fanhong/data/repositories/chapter_repository.dart';
import 'package:fanhong/data/repositories/local_library.dart';
import 'package:fanhong/data/repositories/settings_repository.dart';
import 'package:fanhong/features/reader/reader_page.dart';

void main() {
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('fanhong_reader_');
    await AppPaths.forTesting(root);
    await SettingsRepository.instance.load();
    ChapterRepository.instance.localReader = LocalLibrary.instance.readChapter;
  });

  tearDown(() async {
    ChapterRepository.instance.localReader = null;
    BookshelfRepository.instance.items.clear();
    LocalLibrary.instance.all().clear();
    if (await root.exists()) {
      try {
        await root.delete(recursive: true);
      } catch (_) {}
    }
  });

  /// 造一本两章的本地书，正文足够长（能滚起来）
  Future<(String, List<String>)> seed(WidgetTester tester) async {
    late String bookId;
    late List<String> chapters;
    // 真实文件 IO 必须在 runAsync 里做，testWidgets 默认是假时钟
    await tester.runAsync(() async {
      final txt = File('${root.path}${Platform.pathSeparator}demo.txt');
      txt.writeAsStringSync(
        '第1章 开端\n\n${List.filled(200, '第一段落的内容，用来把这一章撑长一点。').join('\n')}\n'
        '第2章 继续\n\n${List.filled(200, '第二段落的内容，用来把这一章撑长一点。').join('\n')}',
      );
      final local = await LocalLibrary.instance.importFile(txt);
      bookId = local.book.id;
      chapters = LocalLibrary.instance.chaptersOf(bookId).map((c) => c.id).toList();
    });
    return (bookId, chapters);
  }

  Future<void> pumpReader(WidgetTester tester, String bookId, String chapterId) async {
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<SettingsRepository>.value(value: SettingsRepository.instance),
        ChangeNotifierProvider<BookshelfRepository>.value(value: BookshelfRepository.instance),
      ],
      child: MaterialApp(home: ReaderPage(bookId: bookId, chapterId: chapterId)),
    ));
    // 正文是异步取的，别用 pumpAndSettle（滚动条动画不会停）
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 40));
    }
  }

  BookshelfItem shelfItemWith(String bookId, String chapterId, int para) => BookshelfItem(
        book: LocalLibrary.instance.of(bookId)!.book,
        lastReadChapterId: chapterId,
        lastReadParaIndex: para,
        addedAt: '2026-01-01T00:00:00Z',
        updatedAt: '2026-01-01T00:00:00Z',
      );

  testWidgets('进入阅读页会定位到上次读到的段落', (tester) async {
    final (bookId, chapters) = await seed(tester);
    BookshelfRepository.instance.items.add(shelfItemWith(bookId, chapters[1], 120));

    await pumpReader(tester, bookId, chapters[1]);

    final scrollable = tester.state<ScrollableState>(find.byType(Scrollable).first);
    expect(scrollable.position.pixels, greaterThan(0), reason: '有进度却没滚动，等于回到章首');
  });

  testWidgets('进去不动就退出，不会把段号写成 0', (tester) async {
    final (bookId, chapters) = await seed(tester);
    final item = shelfItemWith(bookId, chapters[1], 120);
    BookshelfRepository.instance.items.add(item);

    await pumpReader(tester, bookId, chapters[1]);
    // 直接退出（触发 dispose → flush）
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));

    expect(item.lastReadChapterId, chapters[1]);
    expect(item.lastReadParaIndex, greaterThan(0), reason: '退出时把位置写成了章首');
    expect((item.lastReadParaIndex! - 120).abs(), lessThanOrEqualTo(5), reason: '退出时位置漂了');
  });
}
