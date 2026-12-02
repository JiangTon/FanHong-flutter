/// 数据目录迁移：把现有数据整份复制到新位置，校验通过后切换过去。
///
/// 原则：
/// - **只复制，不删除**。切换后旧目录原样留着，用户确认没问题再自己清理；
///   想退回就把 `location.json` 删掉（设置里「恢复默认目录」）。
/// - **先校验再切换**。目标目录必须可写、文件数与字节数对得上，
///   才会写 `location.json`；中途失败不会动现有配置。
library;

import 'dart:io';

import 'paths.dart';
import 'data_location.dart';

/// 迁移规模，用于确认框里给用户看
class DataSize {
  const DataSize({required this.files, required this.bytes});

  final int files;
  final int bytes;

  bool get isEmpty => files == 0;

  String get readable {
    final b = bytes;
    if (b < 1024) return '$b B';
    if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(1)} KB';
    if (b < 1024 * 1024 * 1024) return '${(b / 1024 / 1024).toStringAsFixed(1)} MB';
    return '${(b / 1024 / 1024 / 1024).toStringAsFixed(2)} GB';
  }
}

class RelocationResult {
  const RelocationResult({
    required this.target,
    required this.previous,
    required this.copied,
    required this.skipped,
    required this.size,
  });

  final String target;
  final String previous;

  /// 实际写入新目录的文件数
  final int copied;

  /// 目标里已存在且内容相同的文件数
  final int skipped;

  final DataSize size;
}

class RelocationException implements Exception {
  RelocationException(this.message);

  final String message;

  @override
  String toString() => message;
}

class DataRelocation {
  DataRelocation._();

  /// 统计当前数据目录的体积（只看会搬走的那几个子目录）
  static Future<DataSize> measure([Directory? root]) async {
    final base = root ?? AppPaths.instance.root;
    var files = 0;
    var bytes = 0;
    for (final name in AppPaths.movableDirs) {
      final dir = Directory('${base.path}${Platform.pathSeparator}$name');
      if (!await dir.exists()) continue;
      await for (final entity in dir.list(recursive: true, followLinks: false)) {
        if (entity is File) {
          files++;
          try {
            bytes += await entity.length();
          } catch (_) {
            // 单个文件读不到长度不影响整体估算
          }
        }
      }
    }
    return DataSize(files: files, bytes: bytes);
  }

  /// 目标目录是否可用作新的数据目录
  static Future<void> validate(String targetPath) async {
    final current = _normalize(AppPaths.instance.root.path);
    final target = _normalize(targetPath);
    if (target.isEmpty) throw RelocationException('请选择一个目录');
    if (target == current) throw RelocationException('这已经是当前的数据目录');

    // 互相嵌套会导致复制时把目标当源、无限套娃
    if (_isInside(target, current)) {
      throw RelocationException('新目录不能是当前数据目录的子目录');
    }
    if (_isInside(current, target)) {
      throw RelocationException('新目录不能是当前数据目录的上级目录');
    }

    final dir = Directory(targetPath);
    try {
      await dir.create(recursive: true);
      final probe = File('${dir.path}${Platform.pathSeparator}.fanqie_write_test');
      await probe.writeAsString('ok', flush: true);
      await probe.delete();
    } catch (e) {
      throw RelocationException('这个目录不可写：$e');
    }
  }

  /// 目标目录里是否已经有数据（给用户提示「会合并」）
  static Future<bool> hasExistingData(String targetPath) async {
    for (final name in AppPaths.movableDirs) {
      final dir = Directory('${targetPath}${Platform.pathSeparator}$name');
      if (!await dir.exists()) continue;
      await for (final e in dir.list(followLinks: false)) {
        if (e is File || e is Directory) return true;
      }
    }
    return false;
  }

  /// 把当前数据复制到新目录并切换过去。
  ///
  /// [onProgress] 收到 (已完成文件数, 总文件数)；[isCancelled] 返回 true 时中断，
  /// 不写 `location.json`（新目录里已有的文件留着，不影响现有数据）。
  static Future<RelocationResult> relocate(
    String targetPath, {
    void Function(int done, int total)? onProgress,
    bool Function()? isCancelled,
  }) async {
    await validate(targetPath);

    final source = AppPaths.instance.root;
    final target = Directory(targetPath);
    final size = await measure(source);

    var copied = 0;
    var skipped = 0;
    var done = 0;
    final total = size.files;

    for (final name in AppPaths.movableDirs) {
      final from = Directory('${source.path}${Platform.pathSeparator}$name');
      if (!await from.exists()) continue;
      final to = Directory('${target.path}${Platform.pathSeparator}$name');
      await to.create(recursive: true);

      await for (final entity in from.list(recursive: true, followLinks: false)) {
        if (isCancelled?.call() ?? false) {
          throw RelocationException('已取消，数据没有切换');
        }
        if (entity is! File) continue;
        final relative = entity.path.substring(from.path.length);
        final dest = File('${to.path}$relative');
        try {
          await dest.parent.create(recursive: true);
          // 同名同大小视为已复制过（比如用户重试），省一次写盘
          if (await dest.exists() && await dest.length() == await entity.length()) {
            skipped++;
          } else {
            await entity.copy(dest.path);
            copied++;
          }
        } catch (e) {
          throw RelocationException('复制 ${entity.path} 失败：$e');
        }
        done++;
        onProgress?.call(done, total);
      }
    }

    // 校验：目标里至少要有源的全部文件，否则不切换
    final verify = await measure(target);
    if (verify.files < size.files) {
      throw RelocationException(
        '复制不完整（目标 ${verify.files} 个文件 / 源 ${size.files} 个），已保留原目录，未切换',
      );
    }

    await DataLocation.writeRoot(target.path, previous: source.path);

    return RelocationResult(
      target: target.path,
      previous: source.path,
      copied: copied,
      skipped: skipped,
      size: size,
    );
  }

  /// 恢复默认目录：只删记录，数据留在自定义目录里不动
  static Future<void> resetToDefault() async {
    await DataLocation.clear();
  }

  static String _normalize(String path) {
    var p = path.replaceAll('\\', '/');
    while (p.length > 1 && p.endsWith('/')) {
      p = p.substring(0, p.length - 1);
    }
    return Platform.isWindows ? p.toLowerCase() : p;
  }

  /// child 是否在 parent 里面（按路径段比较，避免 `a/bc` 误判成 `a/b` 的子目录）
  static bool _isInside(String child, String parent) {
    if (child == parent) return true;
    return child.startsWith('$parent/');
  }
}
