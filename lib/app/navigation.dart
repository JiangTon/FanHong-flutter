/// 页面跳转与全局导航键。
library;

import 'package:flutter/material.dart';

import '../features/detail/book_detail_page.dart';
import '../features/moyu/moyu_page.dart';
import '../features/reader/reader_page.dart';

final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();

/// 外壳当前选中的导航项（0 发现 / 1 搜索 / 2 短剧 / 3 书架 / 4 下载）。
/// 页面里想跳到另一个 tab 时改这个值就行，不用把回调一层层往下传。
final ValueNotifier<int> shellTab = ValueNotifier<int>(0);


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
