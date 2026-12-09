/// 目录抽屉要能点：点章节要跳到那一章。
///
/// 曾经的 bug：抽屉后面挂了一块 Positioned.fill 的「点遮罩关闭抽屉」，
/// 遮罩在 Stack 里排在抽屉之后（也就是盖在抽屉上面），把抽屉的点击全吃了，
/// 表现为「目录 / 书签是死的」。
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:fanhong/core/storage/paths.dart';
import 'package:fanhong/data/repositories/bookshelf_repository.dart';
import 'package:fanhong/data/repositories/chapter_repository.dart';
import 'package:fanhong/data/repositories/local_library.dart';
import 'package:fanhong/data/repositories/settings_repository.dart';
import 'package:fanhong/features/reader/reader_page.dart';
import 'package:fanhong/features/reader/toc_drawer.dart';
import 'package:fanhong/ui/theme/app_theme.dart';
import 'package:fanhong/ui/theme/tokens.dart';

void main() {
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('fanhong_toc_');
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

  testWidgets('点目录里的章节会跳过去', (tester) async {
    late String bookId;
    late String first;
    await tester.runAsync(() async {
      final txt = File('${root.path}${Platform.pathSeparator}demo.txt');
      // 段落别以「第x章」开头，否则会被 TXT 分章正则当成章节标题
      txt.writeAsStringSync(
        '第1章 开端\n\n${List.filled(80, '正文内容，用来把这一章撑长一点。').join('\n')}\n'
        '第2章 继续\n\n${List.filled(80, '正文内容，用来把这一章撑长一点。').join('\n')}',
      );
      final local = await LocalLibrary.instance.importFile(txt);
      bookId = local.book.id;
      first = LocalLibrary.instance.chaptersOf(bookId).first.id;
    });

    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<SettingsRepository>.value(value: SettingsRepository.instance),
        ChangeNotifierProvider<BookshelfRepository>.value(value: BookshelfRepository.instance),
      ],
      child: MaterialApp(
        // 阅读页里的 AppButton 等组件从主题里取色板，必须带上真实主题
        theme: buildTheme(AppColors.light),
        home: ReaderPage(bookId: bookId, chapterId: first),
      ),
    ));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 40));
    }

    // 顶栏的目录按钮（底栏也有「目录」，但抽屉收起时它的页签文字同样在树里，容易点错）
    await tester.tap(find.byIcon(Icons.format_list_bulleted));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 320));
    expect(tester.getTopLeft(find.byType(TocDrawer)).dx, 0, reason: '抽屉没滑出来');
    expect(find.text('第2章 继续'), findsOneWidget, reason: '目录里应该只有一行第二章');

    // 点第二章
    await tester.tap(find.text('第2章 继续'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // 抽屉那一行 + 顶栏标题 + 正文里的章节名 = 3
    expect(find.text('第2章 继续'), findsNWidgets(3), reason: '点章节没反应，抽屉是死的');
  });
}
