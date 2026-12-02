/// 桌面窗口能力的安全封装。
///
/// window_manager 只在桌面平台可用，移动端 / 测试环境调用会抛 MissingPluginException。
/// 全应用统一走这里：不支持时静默降级，界面逻辑不用到处写平台判断。
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

class DesktopWindow {
  DesktopWindow._();

  static bool get supported => Platform.isWindows || Platform.isMacOS || Platform.isLinux;

  static Future<void> _guard(Future<void> Function() action) async {
    if (!supported) return;
    try {
      await action();
    } catch (_) {
      // 窗口能力不可用时不影响阅读
    }
  }

  static Future<void> showAndFocus() => _guard(() async {
        await windowManager.show();
        await windowManager.focus();
      });

  static Future<void> minimize() => _guard(() => windowManager.minimize());

  static Future<void> close() => _guard(() => windowManager.close());

  static Future<void> startDragging() => _guard(() => windowManager.startDragging());

  static Future<void> startResizing(ResizeEdge edge) => _guard(() => windowManager.startResizing(edge));

  /// 右下角拖拽改尺寸（摸鱼浮层用）
  static Future<void> startResizingBottomRight() => startResizing(ResizeEdge.bottomRight);

  static Future<void> toggleMaximize() => _guard(() async {
        if (await windowManager.isMaximized()) {
          await windowManager.unmaximize();
        } else {
          await windowManager.maximize();
        }
      });

  static Future<bool> isFullScreen() async {
    if (!supported) return false;
    try {
      return await windowManager.isFullScreen();
    } catch (_) {
      return false;
    }
  }

  static Future<void> setFullScreen(bool value) => _guard(() => windowManager.setFullScreen(value));

  static Future<void> setAlwaysOnTop(bool value) => _guard(() => windowManager.setAlwaysOnTop(value));

  /// 设置窗口底色，避免启动与切换明暗时闪一下别的颜色
  static Future<void> setBackground(Color color) => _guard(() => windowManager.setBackgroundColor(color));
}
