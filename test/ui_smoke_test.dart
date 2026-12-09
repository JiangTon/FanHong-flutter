import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fanhong/app/app.dart';
import 'package:fanhong/core/storage/paths.dart';
import 'package:fanhong/data/repositories/bookshelf_repository.dart';
import 'package:fanhong/data/repositories/offline_repository.dart';
import 'package:fanhong/data/repositories/settings_repository.dart';

/// 骨架屏有无限循环动画，pumpAndSettle 永远等不到静止；这里按需轮询目标出现
Future<void> waitFor(WidgetTester tester, Finder finder, {int timeoutMs = 4000}) async {
  final deadline = DateTime.now().add(Duration(milliseconds: timeoutMs));
  while (DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 80));
    if (finder.evaluate().isNotEmpty) return;
  }
  expect(finder, findsWidgets, reason: '等待超时');
}

Future<void> boot(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1400, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const FanqieApp());
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  setUpAll(() async {
    final dir = await Directory.systemTemp.createTemp('fanqie_ui_');
    await AppPaths.forTesting(dir);
    // 磁盘读取在 widget 测试的假时钟里不会完成，先在真实异步环境里读好
    await SettingsRepository.instance.load();
    await BookshelfRepository.instance.load();
    await OfflineRepository.instance.refresh();
  });

  testWidgets('主界面：侧栏、发现页与五个页签都能渲染', (tester) async {
    await boot(tester);

    expect(find.text('番红'), findsOneWidget);
    expect(find.text('发现'), findsWidgets);
    expect(find.text('榜单'), findsOneWidget);
    expect(find.text('推荐榜'), findsOneWidget);
    expect(find.text('短剧'), findsWidgets);
    expect(find.text('书架'), findsOneWidget);
    expect(find.text('下载'), findsOneWidget);

    // 短剧页：切过去能渲染标题（网络请求失败也不影响骨架/标题）
    await tester.tap(find.text('短剧').first);
    await waitFor(tester, find.text('短剧'));

    // 搜索页
    await tester.tap(find.text('搜索').first);
    await waitFor(tester, find.text('Enter 搜索'));

    // 书架页：未登录、无数据
    await tester.tap(find.text('书架').first);
    await waitFor(tester, find.text('我的书架'));
    await waitFor(tester, find.text('书架空空如也'));

    // 下载页
    await tester.tap(find.text('下载').first);
    await waitFor(tester, find.text('下载与导出'));
    expect(find.text('离线下载'), findsOneWidget);
    expect(find.text('本地与导出'), findsOneWidget);
  });

  testWidgets('书架 / 历史 / 离线 三个选项卡可切换', (tester) async {
    await boot(tester);

    await tester.tap(find.text('书架').first);
    await waitFor(tester, find.text('我的书架'));

    await tester.tap(find.text('历史'));
    await waitFor(tester, find.text('阅读历史'));
    expect(find.text('登录后可以看到最近在读的书'), findsOneWidget);

    await tester.tap(find.text('离线'));
    await waitFor(tester, find.text('离线书籍'));
    await waitFor(tester, find.text('还没有离线书籍'));
  });

  testWidgets('设置弹窗与关于弹窗可以打开', (tester) async {
    await boot(tester);

    await tester.tap(find.byTooltip('设置'));
    await waitFor(tester, find.text('外观与阅读'));
    // 左栏分区导航：点进「备份与恢复」与「WebDAV 备份」都能渲染对应内容
    await tester.tap(find.text('备份与恢复'));
    await waitFor(tester, find.text('备份与恢复'));
    await tester.tap(find.text('WebDAV 备份').first);
    await waitFor(tester, find.text('WebDAV 备份'));

    // 关闭设置（弹窗右上角的 ×，注意不要点到窗口按钮）
    await tester.tap(find.descendant(of: find.byType(Dialog), matching: find.byIcon(Icons.close)).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(Dialog), findsNothing);
    expect(find.text('外观与阅读'), findsNothing);

    await tester.tap(find.byTooltip('开源与关于'));
    await waitFor(tester, find.text('相关链接'));
    expect(find.text('本项目源码'), findsOneWidget);
  });
}
