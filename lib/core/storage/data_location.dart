/// 数据目录的落点记录。
///
/// 只记一个「用户把数据放到哪了」，存在系统默认目录下的 `location.json`：
/// 这样无论数据搬到哪里，启动时都能从默认目录问出真实位置；
/// 删掉这个文件就等于回到默认目录。
library;

import 'dart:convert';
import 'dart:io';

import 'paths.dart';

class DataLocation {
  DataLocation._();

  static const String fileName = 'location.json';

  static File get _file =>
      File('${AppPaths.defaultRoot.path}${Platform.pathSeparator}$fileName');

  /// 读用户指定的目录；没有记录或记录损坏时返回 null（代表用默认目录）
  static Future<String?> readRoot() async {
    try {
      final file = _file;
      if (!await file.exists()) return null;
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return null;
      final data = jsonDecode(raw);
      if (data is! Map) return null;
      final root = '${data['root'] ?? ''}'.trim();
      return root.isEmpty ? null : root;
    } catch (_) {
      return null;
    }
  }

  /// 记录新位置。写之前先把整个文件写完再替换，避免半截文件
  static Future<void> writeRoot(String root, {String? previous}) async {
    final payload = <String, dynamic>{
      'root': root,
      if (previous != null && previous.isNotEmpty) 'previous': previous,
      'updatedAt': DateTime.now().toIso8601String(),
    };
    final file = _file;
    await file.parent.create(recursive: true);
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(const JsonEncoder.withIndent('  ').convert(payload), flush: true);
    if (await file.exists()) await file.delete();
    await tmp.rename(file.path);
  }

  /// 回到默认目录
  static Future<void> clear() async {
    try {
      final file = _file;
      if (await file.exists()) await file.delete();
    } catch (_) {
      // 删不掉也不影响启动：readRoot 读不到就当默认
    }
  }
}
