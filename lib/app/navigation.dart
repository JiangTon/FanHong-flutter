/// 页面跳转与全局导航键。
library;

import 'package:flutter/material.dart';

import '../features/detail/book_detail_page.dart';
import '../features/moyu/moyu_page.dart';
import '../features/reader/reader_page.dart';

final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();

/// 外壳页签索引。增删页签只改这里，别在各处硬编码数字——
/// 之前角标错位、Ctrl+K 跳错 tab 都是硬编码索引导致的。
class ShellTabs {
  static const int discover = 0;
  static const int drama = 1;
  static const int search = 2;
  static const int bookshelf = 3;
  static const int downloads = 4;
}

/// 外壳当前选中的导航项。页面想跳到另一个 tab 时改这个值，不用把回调一层层往下传。
final ValueNotifier<int> shellTab = ValueNotifier<int>(ShellTabs.discover);


NavigatorState? get _nav => rootNavigatorKey.currentState;

Future<void> openBook(String bookId) async {
  await _nav?.push(MaterialPageRoute(builder: (_) => BookDetailPage(bookId: bookId)));
}

Future<void> openReader(String bookId, String chapterId) async {
  await _nav?.push(MaterialPageRoute(builder: (_) => ReaderPage(bookId: bookId, chapterId: chapterId)));
}

Future<void> openMoyu(String bookId, String chapterId, int para) async {
  await _nav?.push(PageRouteBuilder(
    opaque: false,
    barrierColor: Colors.transparent,
    pageBuilder: (_, __, ___) => MoyuPage(bookId: bookId, chapterId: chapterId, para: para),
  ));
}

void popPage([Object? result]) {
  final nav = _nav;
  if (nav != null && nav.canPop()) nav.pop(result);
}

/// 回到主界面（导航栈第一个路由），清掉详情页等中间层。
///
/// 阅读页的 Esc / 返回用它：从「发现/搜索 → 详情页 → 阅读页」进来时，
/// 一步回到主界面并停在原 tab，而不是退回详情页；从书架直接进阅读页时，
/// 栈里只有阅读页，效果等同于普通返回。
void popToShell() {
  final nav = _nav;
  if (nav == null) return;
  nav.popUntil((route) => route.isFirst);
}
