/// JSON 文件的读写与串行化：多个模块可能同时读写同一个文件，用一把异步锁排队。
library;

import 'dart:convert';
import 'dart:io';

class JsonStore {
  static final Map<String, Future<void>> _locks = {};

  /// 同一路径的读写按提交顺序串行执行
  static Future<T> _serialize<T>(String path, Future<T> Function() action) async {
    final previous = _locks[path] ?? Future<void>.value();
    final completer = previous.then((_) => action());
    _locks[path] = completer.then((_) {}, onError: (_) {});
    try {
      return await completer;
    } finally {
      if (identical(_locks[path], completer)) _locks.remove(path);
    }
  }

  static Future<dynamic> read(String path, {dynamic fallback}) async {
    try {
      final file = File(path);
      if (!await file.exists()) return fallback;
      final text = await file.readAsString();
      if (text.trim().isEmpty) return fallback;
      return jsonDecode(text);
    } catch (_) {
      return fallback;
    }
  }

  static Future<void> write(String path, dynamic data) {
    return _serialize(path, () async {
      try {
        final file = File(path);
        await file.parent.create(recursive: true);
        final tmp = File('$path.tmp');
        await tmp.writeAsString(const JsonEncoder.withIndent('  ').convert(data), flush: true);
        await tmp.rename(path);
      } catch (_) {
        // 写失败只影响本地记录，不打断阅读
      }
    });
  }

  static Future<T> update<T>(String path, dynamic initial, T Function(dynamic data) mutate) {
    return _serialize<T>(path, () async {
      dynamic data = initial;
      try {
        final file = File(path);
        if (await file.exists()) {
          final text = await file.readAsString();
          if (text.trim().isNotEmpty) data = jsonDecode(text);
        }
      } catch (_) {
        data = initial;
      }
      final result = mutate(data);
      try {
        final file = File(path);
        await file.parent.create(recursive: true);
        final tmp = File('$path.tmp');
        await tmp.writeAsString(const JsonEncoder.withIndent('  ').convert(data), flush: true);
        await tmp.rename(path);
      } catch (_) {}
      return result;
    });
  }

  static Future<void> remove(String path) async {
    try {
      final f = File(path);
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }
}
