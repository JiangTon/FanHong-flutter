/// 桌面平台的小工具：打开文件夹、格式化体积。
library;

import 'dart:io';

Future<void> openInExplorer(String path) async {
  try {
    if (Platform.isWindows) {
      await Process.start('explorer', [path], mode: ProcessStartMode.detached);
    } else if (Platform.isMacOS) {
      await Process.start('open', [path], mode: ProcessStartMode.detached);
    } else {
      await Process.start('xdg-open', [path], mode: ProcessStartMode.detached);
    }
  } catch (_) {}
}

/// 重启自身。改完数据目录后需要重新加载所有仓库，重开一次最干净。
Future<void> relaunchApp() async {
  try {
    await Process.start(Platform.resolvedExecutable, const [], mode: ProcessStartMode.detached);
  } catch (_) {
    // 起不来就只退出，用户手动再开一次
  }
  exit(0);
}

String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  if (bytes < 1024 * 1024 * 1024) return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  return '${(bytes / 1024 / 1024 / 1024).toStringAsFixed(2)} GB';
}

String formatTime(DateTime time) {
  final now = DateTime.now();
  final hm = '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
  if (time.year == now.year && time.month == now.month && time.day == now.day) return '今天 $hm';
  return '${time.year}-${time.month.toString().padLeft(2, '0')}-${time.day.toString().padLeft(2, '0')} $hm';
}
