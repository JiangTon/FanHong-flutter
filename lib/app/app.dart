/// 应用根：主题跟随外观设置，全局 Provider 注入各仓库。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/bookshelf_repository.dart';
import '../data/repositories/offline_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../ui/theme/app_theme.dart';
import '../ui/theme/tokens.dart';
import 'navigation.dart';
import 'shell.dart';

class FanqieApp extends StatefulWidget {
  const FanqieApp({super.key});

  @override
  State<FanqieApp> createState() => _FanqieAppState();
}

class _FanqieAppState extends State<FanqieApp> with WidgetsBindingObserver {
  Brightness _platformBrightness = Brightness.light;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _platformBrightness = WidgetsBinding.instance.platformDispatcher.platformBrightness;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() {
    setState(() {
      _platformBrightness = WidgetsBinding.instance.platformDispatcher.platformBrightness;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<SettingsRepository>.value(value: SettingsRepository.instance),
        ChangeNotifierProvider<BookshelfRepository>.value(value: BookshelfRepository.instance),
        ChangeNotifierProvider<OfflineRepository>.value(value: OfflineRepository.instance),
      ],
      child: Consumer<SettingsRepository>(
        builder: (context, settings, _) {
          final dark = switch (settings.appearance) {
            Appearance.dark => true,
            Appearance.light => false,
            Appearance.system => _platformBrightness == Brightness.dark,
          };
          final colors = dark ? AppColors.dark : AppColors.light;
          return MaterialApp(
            title: '番茄故事',
            debugShowCheckedModeBanner: false,
            navigatorKey: rootNavigatorKey,
            theme: buildTheme(colors),
            scrollBehavior: const MaterialScrollBehavior().copyWith(
              scrollbars: true,
              overscroll: false,
            ),
            home: const ShellPage(),
          );
        },
      ),
    );
  }
}
