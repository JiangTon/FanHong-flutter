import 'dart:io';

import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import 'app/app.dart';
import 'core/desktop_window.dart';
import 'core/storage/paths.dart';
import 'data/repositories/bookshelf_repository.dart';
import 'data/repositories/chapter_repository.dart';
import 'data/repositories/local_library.dart';
import 'data/repositories/offline_repository.dart';
import 'data/repositories/settings_repository.dart';
import 'data/sources/fanqie/app_api.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppPaths.init();
  await SettingsRepository.instance.load();
  await LocalLibrary.instance.loadAll();

  // 正文来源：离线包 → 本地导入 → 磁盘缓存 → 网络
  ChapterRepository.instance
    ..offlineReader = OfflineRepository.instance.read
    ..localReader = LocalLibrary.instance.readChapter;

  if (DesktopWindow.supported) {
    await windowManager.ensureInitialized();
    final options = WindowOptions(
      size: const Size(1200, 800),
      minimumSize: const Size(900, 620),
      center: true,
      title: '番茄故事',
      backgroundColor: const Color(0xFFFAF9F5),
      titleBarStyle: TitleBarStyle.hidden,
      windowButtonVisibility: Platform.isMacOS,
    );
    await windowManager.waitUntilReadyToShow(options, DesktopWindow.showAndFocus);
  }

  // 后台加载：书架（登录时会同步云端）、离线列表、接口预热
  BookshelfRepository.instance.load();
  OfflineRepository.instance.refresh();
  AppApi.instance.warm();
  ChapterRepository.instance.prune();

  runApp(const FanqieApp());
}
