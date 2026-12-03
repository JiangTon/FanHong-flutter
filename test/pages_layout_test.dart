import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:fanqie_story/core/storage/paths.dart';
import 'package:fanqie_story/data/repositories/bookshelf_repository.dart';
import 'package:fanqie_story/data/repositories/offline_repository.dart';
import 'package:fanqie_story/data/repositories/settings_repository.dart';
import 'package:fanqie_story/data/models/book.dart';
import 'package:fanqie_story/features/discover/discover_page.dart';
import 'package:fanqie_story/features/drama/drama_page.dart';
import 'package:fanqie_story/features/search/search_page.dart';
import 'package:fanqie_story/ui/theme/app_theme.dart';
import 'package:fanqie_story/ui/theme/tokens.dart';
import 'package:fanqie_story/ui/widgets/common.dart';

Widget wrap(Widget child) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<SettingsRepository>.value(value: SettingsRepository.instance),
      ChangeNotifierProvider<BookshelfRepository>.value(value: BookshelfRepository.instance),
      ChangeNotifierProvider<OfflineRepository>.value(value: OfflineRepository.instance),
    ],
    child: MaterialApp(
      theme: buildTheme(AppColors.light),
      home: Scaffold(body: Padding(padding: const EdgeInsets.all(24), child: child)),
    ),
  );
}

void _noop() {}

void main() {
  setUpAll(() async {
    final dir = await Directory.systemTemp.createTemp('fanqie_layout_');
    await AppPaths.forTesting(dir);
    await SettingsRepository.instance.load();
  });

  testWidgets('空状态在内容区居中（不贴左上角）', (tester) async {
    tester.view.physicalSize = const Size(1000, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(AppColors.light),
      home: const Scaffold(
        body: Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('我的书架'),
              SizedBox(height: 18),
              Expanded(
                child: EmptyState(
                  title: '书架空空如也',
                  description: '去发现或搜索页面添加喜欢的书籍，\n也可以在「下载」页导入本地 TXT / EPUB',
                ),
              ),
            ],
          ),
        ),
      ),
    ));
    await tester.pump();

    // 内容区 = 1000x700 去掉 24 的边距与标题高度，取一块可居中的区域
    final area = tester.getRect(find.byType(Expanded).hitTestable().first);
    final icon = tester.getRect(find.byIcon(Icons.auto_stories_outlined));
    final title = tester.getRect(find.text('书架空空如也'));

    expect(title.center.dx, closeTo(area.center.dx, 1.5), reason: '提示文字应在内容区水平居中');
    expect(icon.center.dx, closeTo(area.center.dx, 1.5), reason: '图标应与文字同轴');
    // 垂直方向以整块为中心：图标在中心上方，说明没贴到顶部
    expect(icon.center.dy, lessThan(area.center.dy));
    expect(icon.top, greaterThan(area.top + 40), reason: '不该贴着顶部');
  });

  // 620x700 略小于最小窗口 900 宽时的内容区（侧栏 224 + 左右留白 60 = 616）
  testWidgets('首屏推荐卡在窄宽度不溢出（长书名 + 两行简介）', (tester) async {
    const book = Book(
      id: '1',
      title: '长夜将尽时，灯还亮着一整晚',
      author: '沈砚',
      description: '一个旧书店、一场下了四十年的雨，和三个不肯离开的人。编辑读完最后一页，在备忘录里只写了四个字：值得一读。',
      wordCount: 1280000,
      status: '已完结',
      category: '都市',
    );
    for (final width in [1200.0, 900.0, 620.0]) {
      tester.view.physicalSize = Size(width, 420);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(wrap(const SizedBox(
        width: double.infinity,
        child: DiscoverHero(book: book, next: book, onRead: _noop, onOpen: _noop),
      )));
      await tester.pump();
      expect(tester.takeException(), isNull, reason: '${width.toInt()} 宽的首屏不应溢出');
    }
  });

  for (final size in [const Size(1200, 800), const Size(900, 620), const Size(620, 700)]) {
    testWidgets('发现页在 ${size.width.toInt()}x${size.height.toInt()} 不溢出', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(wrap(const DiscoverPage()));
      await tester.pump(const Duration(milliseconds: 300));

      // 一级榜单 + 二级分类都应在
      expect(find.text('推荐榜'), findsOneWidget);
      expect(find.text('完本榜'), findsOneWidget);
      expect(find.text('巅峰榜'), findsOneWidget);
      expect(find.text('新书榜'), findsOneWidget);
      expect(find.text('分类'), findsOneWidget);
      expect(find.text('全部'), findsOneWidget);
      expect(find.text('男频'), findsOneWidget);
      expect(find.text('女频'), findsOneWidget);

      // 点「男频」后展开该性别的分类
      await tester.tap(find.text('男频'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('西方奇幻'), findsOneWidget);

      // 19 个分类要一次铺开：后面几个必须换到下一行，而不是被横向裁掉
      final first = tester.getRect(find.text('西方奇幻'));
      final last = tester.getRect(find.text('男频衍生'));
      expect(last.top, greaterThan(first.top), reason: '分类应换行而不是挤在一行');
      expect(last.left, lessThan(size.width - 24), reason: '最后一个分类不能超出右边界');
      expect(tester.takeException(), isNull);
    });

    testWidgets('分类书库在 ${size.width.toInt()}x${size.height.toInt()} 不溢出', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(wrap(const DiscoverPage()));
      await tester.pump(const Duration(milliseconds: 200));

      // 切到「分类」页
      await tester.tap(find.text('分类').first);
      await tester.pump(const Duration(milliseconds: 300));

      // 性别 / 榜单 / 分类 / 状态 / 排序 都要在
      expect(find.text('男频'), findsWidgets);
      expect(find.text('阅读榜'), findsWidgets);
      expect(find.text('已完结'), findsOneWidget);
      expect(find.text('榜单序'), findsOneWidget);
      expect(find.text('字数'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('短剧页在 ${size.width.toInt()}x${size.height.toInt()} 不溢出', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(wrap(const DramaPage()));
      await tester.pump(const Duration(milliseconds: 300));

      // 标题、搜索框、题材入口都应在
      expect(find.text('短剧'), findsOneWidget);
      expect(find.text('搜剧名、题材或主演'), findsOneWidget);
      expect(find.text('总裁'), findsOneWidget);
      expect(find.text('热门'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('搜索页在 ${size.width.toInt()}x${size.height.toInt()} 不溢出', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(wrap(const SearchPage()));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('搜书名、作者，或粘贴 fanqienovel.com 链接'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
