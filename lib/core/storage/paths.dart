/// 应用数据目录。桌面端与移动端用同一套结构，方便后续换平台或复用：
///
/// ```
/// <root>/
///   data/        书架、设置、书签、账号、设备、离线 metadata
///   cache/       章节正文缓存
///   offline/     整本离线（catalog.json + chapters/*.json）
///   exports/     导出的 TXT / EPUB
///   imports/     导入的本地书
/// ```
///
/// 数据目录可以改：真实位置记录在「默认目录」下的 `location.json` 里，
/// 启动时先读它，指到哪就从哪加载。默认目录本身永远保留，作为找回数据的锚点。
library;

import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'data_location.dart';

class AppPaths {
  AppPaths._(this.root, {this.isCustom = false});

  final Directory root;

  /// 是否在用用户指定的目录（false 表示还在系统默认位置）
  final bool isCustom;

  static AppPaths? _instance;
  static Directory? _defaultRoot;

  /// 系统默认的数据目录（自定义目录失效时回落到这里）
  static Directory get defaultRoot {
    final d = _defaultRoot;
    if (d == null) throw StateError('AppPaths 尚未初始化');
    return d;
  }

  static AppPaths get instance {
    final i = _instance;
    if (i == null) throw StateError('AppPaths 尚未初始化，请先 await AppPaths.init()');
    return i;
  }

  /// 测试用：直接指定数据目录，跳过 path_provider
  static Future<AppPaths> forTesting(Directory dir) async {
    _defaultRoot = dir;
    final paths = AppPaths._(dir);
    await paths.ensure();
    _instance = paths;
    return paths;
  }

  static Future<AppPaths> init() async {
    if (_instance != null) return _instance!;
    // path_provider 返回的已经是按应用隔离的目录（Windows 上是
    // %APPDATA%\<org>\<app>），不再多套一层，避免出现 fanhong\fanhong
    final support = await getApplicationSupportDirectory();
    // 1.5.0 之前应用叫 fanqie_story，数据在隔壁目录；改名后先搬过来，
    // 否则用户的书架、离线包和登录状态会像「消失」了一样
    await _migrateLegacyData(support);
    await support.create(recursive: true);
    _defaultRoot = support;

    var dir = support;
    var custom = false;
    final saved = await DataLocation.readRoot();
    if (saved != null && saved != support.path) {
      final candidate = Directory(saved);
      if (await _usable(candidate)) {
        dir = candidate;
        custom = true;
      } else {
        // 用户可能把目录挪走了（U 盘、移动硬盘）：回落到默认目录，
        // 并清掉标记，免得每次启动都白试一遍
        await DataLocation.clear();
      }
    }

    final paths = AppPaths._(dir, isCustom: custom);
    await paths.ensure();
    _instance = paths;
    return paths;
  }

  /// 旧版本（叫 fanqie_story 时）的数据目录：%APPDATA%\com.fanqie\fanqie_story。
  /// 新目录还是空的、旧目录存在，就把内容复制过去；只复制不删除，出问题还能回退。
  static Future<void> _migrateLegacyData(Directory support) async {
    try {
      final sep = Platform.pathSeparator;
      final legacy = Directory('${support.parent.path}${sep}fanqie_story');
      if (!legacy.existsSync() || !legacy.listSync().isNotEmpty) return;
      if (support.existsSync() && support.listSync().isNotEmpty) return;
      await support.create(recursive: true);
      await _copyDir(legacy, support);
    } catch (_) {
      // 迁移失败不影响启动：新目录照常建，用户可以在设置里手动指回旧目录
    }
  }

  static Future<void> _copyDir(Directory from, Directory to) async {
    final sep = Platform.pathSeparator;
    await to.create(recursive: true);
    for (final entity in from.listSync(followLinks: false)) {
      final name = entity.path.split(sep).last;
      final target = '${to.path}$sep$name';
      if (entity is Directory) {
        await _copyDir(entity, Directory(target));
      } else if (entity is File) {
        final file = File(target);
        if (!file.existsSync()) await entity.copy(target);
      }
    }
  }

  /// 能创建、能写文件，才算可用
  static Future<bool> _usable(Directory dir) async {    try {
      await dir.create(recursive: true);
      final probe = File('${dir.path}${Platform.pathSeparator}.fanqie_write_test');
      await probe.writeAsString('ok', flush: true);
      await probe.delete();
      return true;
    } catch (_) {
      return false;
    }
  }

  String _p(String name) => '${root.path}${Platform.pathSeparator}$name';

  Directory get dataDir => Directory(_p('data'));
  Directory get cacheDir => Directory(_p('cache'));
  Directory get chapterCacheDir => Directory('${cacheDir.path}${Platform.pathSeparator}chapters');
  Directory get offlineRoot => Directory(_p('offline'));
  Directory get exportsDir => Directory(_p('exports'));
  Directory get importsDir => Directory(_p('imports'));

  /// 要跟着数据一起搬走的目录（相对 root 的名字）
  static const List<String> movableDirs = ['data', 'cache', 'offline', 'exports', 'imports'];

  Directory offlineDir(String bookId) => Directory('${offlineRoot.path}${Platform.pathSeparator}$bookId');
  Directory offlineChaptersDir(String bookId) =>
      Directory('${offlineDir(bookId).path}${Platform.pathSeparator}chapters');

  Future<void> ensure() async {
    for (final d in [dataDir, chapterCacheDir, offlineRoot, exportsDir, importsDir]) {
      await d.create(recursive: true);
    }
  }

  String dataFile(String name) => '${dataDir.path}${Platform.pathSeparator}$name';
}
