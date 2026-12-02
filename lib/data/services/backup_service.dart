/// 备份与恢复：本地 zip / JSON，以及可选的 WebDAV。
///
/// 备份的是「阅读数据」——书架、阅读进度、书签、阅读设置与外观，不含正文缓存与账号 Cookie。
library;

import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';

import '../../core/net/http.dart';
import '../../core/storage/paths.dart';
import '../repositories/bookshelf_repository.dart';
import '../repositories/settings_repository.dart';

class BackupService {
  BackupService._();

  static const List<String> _files = ['bookshelf.json', 'bookmarks.json', 'settings.json', 'appearance.json'];

  static Future<File> createLocalBackup([Directory? target]) async {
    final dir = target ?? AppPaths.instance.exportsDir;
    await dir.create(recursive: true);
    final archive = Archive();
    for (final name in _files) {
      final f = File(AppPaths.instance.dataFile(name));
      if (!f.existsSync()) continue;
      final bytes = await f.readAsBytes();
      archive.addFile(ArchiveFile(name, bytes.length, bytes));
    }
    final stamp = DateTime.now();
    final name = 'fanqie-backup-${stamp.year}'
        '${stamp.month.toString().padLeft(2, '0')}'
        '${stamp.day.toString().padLeft(2, '0')}-'
        '${stamp.hour.toString().padLeft(2, '0')}'
        '${stamp.minute.toString().padLeft(2, '0')}';
    final file = File('${dir.path}${Platform.pathSeparator}$name.zip');
    await file.writeAsBytes(ZipEncoder().encode(archive) ?? const <int>[], flush: true);
    return file;
  }

  static Future<int> restoreLocalBackup(File file) async {
    final archive = ZipDecoder().decodeBytes(await file.readAsBytes());
    var restored = 0;
    for (final entry in archive.files) {
      if (entry.size == 0) continue;
      if (!_files.contains(entry.name)) continue;
      final target = File(AppPaths.instance.dataFile(entry.name));
      await target.parent.create(recursive: true);
      await target.writeAsBytes(entry.content as List<int>? ?? <int>[], flush: true);
      restored++;
    }
    await BookshelfRepository.instance.load();
    await SettingsRepository.instance.load();
    return restored;
  }

  // ------------------------------------------------------------------ WebDAV
  static String _basicAuth(String user, String password) =>
      'Basic ${base64.encode(utf8.encode('$user:$password'))}';

  static String _joinUrl(String base, List<String> segments) {
    var url = base.trim();
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    return '$url/${segments.map(Uri.encodeComponent).join('/')}';
  }

  /// 上传最近一次备份；返回远端地址
  static Future<String> uploadWebDav(File backup, WebDavConfig config) async {
    if (!config.enabled) throw HttpError('请先填写 WebDAV 地址');
    final headers = <String, String>{};
    if (config.username.isNotEmpty) {
      headers['Authorization'] = _basicAuth(config.username, config.password);
    }
    // 目录不存在时先建（失败不致命，部分服务会自动创建）
    final folderUrl = _joinUrl(config.url, [config.folder]);
    try {
      final mkcol = HttpReq(folderUrl)
        ..method = 'MKCOL'
        ..withHeaders(headers);
      await mkcol.send();
    } catch (_) {}

    final target = _joinUrl(config.url, [config.folder, backup.uri.pathSegments.last]);
    final req = HttpReq(target)
      ..method = 'PUT'
      ..withHeaders({
        ...headers,
        'Content-Type': 'application/zip',
      })
      ..post(await backup.readAsBytes());
    final res = await req.send();
    if (res.status >= 300) throw HttpError('WebDAV 上传失败：HTTP ${res.status}');
    return target;
  }

  /// 从 WebDAV 拉取指定文件名（默认取最新备份），返回保存到本地的文件
  static Future<File> downloadWebDav(WebDavConfig config, {String? fileName}) async {
    if (!config.enabled) throw HttpError('请先填写 WebDAV 地址');
    final headers = <String, String>{};
    if (config.username.isNotEmpty) {
      headers['Authorization'] = _basicAuth(config.username, config.password);
    }
    var name = fileName;
    if (name == null || name.isEmpty) {
      // PROPFIND 列出目录，取最新的 .zip
      final req = HttpReq(_joinUrl(config.url, [config.folder]))
        ..method = 'PROPFIND'
        ..withHeaders({...headers, 'Depth': '1'});
      final res = await req.send();
      final names = RegExp(r'<[^>]*href[^>]*>([^<]+)</[^>]*>')
          .allMatches(res.text)
          .map((m) => Uri.decodeFull(m.group(1)!.trim()))
          .where((p) => p.toLowerCase().endsWith('.zip'))
          .toList()
        ..sort();
      if (names.isEmpty) throw HttpError('WebDAV 上没有找到备份文件');
      name = names.last.split('/').last;
    }
    final target = _joinUrl(config.url, [config.folder, name]);
    final res = await HttpReq.get(target).withHeaders(headers).send();
    if (res.status >= 300) throw HttpError('WebDAV 下载失败：HTTP ${res.status}');
    final dir = AppPaths.instance.exportsDir;
    await dir.create(recursive: true);
    final file = File('${dir.path}${Platform.pathSeparator}webdav-$name');
    await file.writeAsBytes(res.bytes, flush: true);
    return file;
  }
}
