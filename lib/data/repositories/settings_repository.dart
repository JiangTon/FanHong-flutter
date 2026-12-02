/// 应用设置：外观、阅读排版、导出偏好、WebDAV 备份配置。
library;

import 'package:flutter/material.dart';

import '../../core/storage/json_store.dart';
import '../../core/storage/paths.dart';
import '../models/library.dart';

enum Appearance { system, light, dark }

class WebDavConfig {
  const WebDavConfig({this.url = '', this.username = '', this.password = '', this.folder = 'FanqieStory'});

  final String url;
  final String username;
  final String password;
  final String folder;

  bool get enabled => url.trim().isNotEmpty;

  Map<String, dynamic> toJson() => {'url': url, 'username': username, 'password': password, 'folder': folder};

  factory WebDavConfig.fromJson(Map<String, dynamic>? json) => WebDavConfig(
        url: '${json?['url'] ?? ''}',
        username: '${json?['username'] ?? ''}',
        password: '${json?['password'] ?? ''}',
        folder: '${json?['folder'] ?? 'FanqieStory'}',
      );

  WebDavConfig copyWith({String? url, String? username, String? password, String? folder}) => WebDavConfig(
        url: url ?? this.url,
        username: username ?? this.username,
        password: password ?? this.password,
        folder: folder ?? this.folder,
      );
}

class SettingsRepository extends ChangeNotifier {
  SettingsRepository._();

  static final SettingsRepository instance = SettingsRepository._();

  Appearance appearance = Appearance.system;
  ReaderSettings reader = const ReaderSettings();
  WebDavConfig webdav = const WebDavConfig();

  /// 导出时是否同时保存分段目录（EPUB 用）
  bool splitChapters = true;

  String get _appearanceFile => AppPaths.instance.dataFile('appearance.json');
  String get _readerFile => AppPaths.instance.dataFile('settings.json');
  String get _webdavFile => AppPaths.instance.dataFile('webdav.json');

  Future<void> load() async {
    final mode = await JsonStore.read(_appearanceFile, fallback: 'system');
    appearance = Appearance.values.firstWhere(
      (e) => e.name == mode,
      orElse: () => Appearance.system,
    );
    final rawReader = await JsonStore.read(_readerFile, fallback: const {});
    reader = ReaderSettings.fromJson(rawReader is Map ? Map<String, dynamic>.from(rawReader) : null);
    final rawDav = await JsonStore.read(_webdavFile, fallback: const {});
    webdav = WebDavConfig.fromJson(rawDav is Map ? Map<String, dynamic>.from(rawDav) : null);
    notifyListeners();
  }

  bool isDark(BuildContext context) {
    switch (appearance) {
      case Appearance.dark:
        return true;
      case Appearance.light:
        return false;
      case Appearance.system:
        return MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    }
  }

  Future<void> cycleAppearance() async {
    final next = Appearance.values[(appearance.index + 1) % Appearance.values.length];
    await setAppearance(next);
  }

  Future<void> setAppearance(Appearance mode) async {
    appearance = mode;
    notifyListeners();
    await JsonStore.write(_appearanceFile, mode.name);
  }

  Future<void> updateReader(ReaderSettings next) async {
    reader = next;
    notifyListeners();
    await JsonStore.write(_readerFile, next.toJson());
  }

  Future<void> updateWebDav(WebDavConfig config) async {
    webdav = config;
    notifyListeners();
    await JsonStore.write(_webdavFile, config.toJson());
  }

  Future<void> setSplitChapters(bool value) async {
    splitChapters = value;
    notifyListeners();
  }

  String get appearanceLabel => switch (appearance) {
        Appearance.system => '跟随系统',
        Appearance.light => '浅色',
        Appearance.dark => '深色',
      };
}
