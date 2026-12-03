/// 设计令牌：暖象牙纸面 + 陶土橙。
///
/// 分层思路和网页原型一致——卡片比背景更亮，靠极细描边和很轻的阴影拉开层次，
/// 而不是靠大块深色。深色主题下反过来：背景更暗、卡片略亮一档。
library;

import 'package:flutter/material.dart';

class AppColors {
  const AppColors({
    required this.bgPrimary,
    required this.bgSecondary,
    required this.bgCard,
    required this.bgCardAlt,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.accent,
    required this.accentHover,
    required this.accentLight,
    required this.accentSoft,
    required this.accentSoftStrong,
    required this.onAccent,
    required this.border,
    required this.borderStrong,
    required this.hover,
    required this.active,
    required this.danger,
    required this.brightness,
  });

  /// 页面底色
  final Color bgPrimary;

  /// 侧栏 / 次级底色
  final Color bgSecondary;

  /// 卡片、气泡、输入框（比背景亮）
  final Color bgCard;

  /// 卡片内部的浅底（分段控件槽、进度条底）
  final Color bgCardAlt;

  final Color textPrimary;
  final Color textSecondary;

  /// 更弱的一档：说明文字、时间、计数
  final Color textTertiary;

  final Color accent;
  final Color accentHover;

  /// 强调色的亮端，用于渐变按钮 / 进度条
  final Color accentLight;

  /// 强调色 10% 底
  final Color accentSoft;

  /// 强调色 20% 底
  final Color accentSoftStrong;

  final Color onAccent;

  /// 发丝分割线
  final Color border;

  /// 稍重一档的描边（控件外框）
  final Color borderStrong;

  final Color hover;
  final Color active;
  final Color danger;
  final Brightness brightness;

  bool get isDark => brightness == Brightness.dark;

  /// 主按钮与进度条用的竖向渐变
  LinearGradient get accentGradient => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [accentLight, accent],
      );

  List<BoxShadow> get shadowSm => isDark
      ? const [BoxShadow(color: Color(0x4D000000), blurRadius: 2, offset: Offset(0, 1))]
      : const [
          BoxShadow(color: Color(0x0D3D3929), blurRadius: 2, offset: Offset(0, 1)),
          BoxShadow(color: Color(0x0A3D3929), blurRadius: 8, offset: Offset(0, 2)),
        ];

  List<BoxShadow> get shadowMd => isDark
      ? const [
          BoxShadow(color: Color(0x59000000), blurRadius: 10, offset: Offset(0, 4)),
          BoxShadow(color: Color(0x59000000), blurRadius: 40, offset: Offset(0, 16)),
        ]
      : const [
          BoxShadow(color: Color(0x0F3D3929), blurRadius: 6, offset: Offset(0, 2)),
          BoxShadow(color: Color(0x1A3D3929), blurRadius: 32, offset: Offset(0, 12)),
        ];

  List<BoxShadow> get shadowLg => isDark
      ? const [
          BoxShadow(color: Color(0x73000000), blurRadius: 24, offset: Offset(0, 10)),
          BoxShadow(color: Color(0x80000000), blurRadius: 80, offset: Offset(0, 40)),
        ]
      : const [
          BoxShadow(color: Color(0x1A3D3929), blurRadius: 20, offset: Offset(0, 8)),
          BoxShadow(color: Color(0x293D3929), blurRadius: 64, offset: Offset(0, 32)),
        ];

  /// 封面投影：比通用阴影更贴身，像纸板书立起来
  List<BoxShadow> get coverShadow => [
        BoxShadow(color: const Color(0xFF1E1A14).withValues(alpha: isDark ? 0.5 : 0.14), blurRadius: 14, offset: const Offset(0, 6)),
        BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.10), blurRadius: 2, offset: const Offset(0, 1)),
      ];

  /// 阅读器纸面
  Color get paperSurface => isDark ? const Color(0xFF1E1C19) : const Color(0xFFF7F4EC);
  Color get paperInk => isDark ? const Color(0xFFD8D4C8) : const Color(0xFF3A362B);

  static const light = AppColors(
    bgPrimary: Color(0xFFFAF9F5),
    bgSecondary: Color(0xFFF4F2EB),
    bgCard: Color(0xFFFFFDF9),
    bgCardAlt: Color(0xFFF6F3EC),
    textPrimary: Color(0xFF2E2A20),
    textSecondary: Color(0xFF6F6C61),
    textTertiary: Color(0xFF9B988D),
    accent: Color(0xFFC96442),
    accentHover: Color(0xFFB4583A),
    accentLight: Color(0xFFE08B6A),
    accentSoft: Color(0x1AC96442),
    accentSoftStrong: Color(0x33C96442),
    onAccent: Colors.white,
    border: Color(0x173D3929),
    borderStrong: Color(0x293D3929),
    hover: Color(0x0D3D3929),
    active: Color(0x143D3929),
    danger: Color(0xFFB5412F),
    brightness: Brightness.light,
  );

  static const dark = AppColors(
    bgPrimary: Color(0xFF1B1A18),
    bgSecondary: Color(0xFF211F1D),
    bgCard: Color(0xFF262420),
    bgCardAlt: Color(0xFF2E2B26),
    textPrimary: Color(0xFFEFECE2),
    textSecondary: Color(0xFFA8A49A),
    textTertiary: Color(0xFF7C786F),
    accent: Color(0xFFD97757),
    accentHover: Color(0xFFE79B7C),
    accentLight: Color(0xFFE79B7C),
    accentSoft: Color(0x29D97757),
    accentSoftStrong: Color(0x47D97757),
    onAccent: Colors.white,
    border: Color(0x14FFFFFF),
    borderStrong: Color(0x24FFFFFF),
    hover: Color(0x0DFFFFFF),
    active: Color(0x14FFFFFF),
    danger: Color(0xFFE5796A),
    brightness: Brightness.dark,
  );

  /// 阅读器主题：象牙 / 纸张 / 夜间
  static const ivory = light;

  static const paper = AppColors(
    bgPrimary: Color(0xFFF0EEE6),
    bgSecondary: Color(0xFFE8E5DA),
    bgCard: Color(0xFFF7F4EC),
    bgCardAlt: Color(0xFFE0DCD0),
    textPrimary: Color(0xFF2E2A20),
    textSecondary: Color(0xFF6F6C61),
    textTertiary: Color(0xFF9B988D),
    accent: Color(0xFFC96442),
    accentHover: Color(0xFFB4583A),
    accentLight: Color(0xFFE08B6A),
    accentSoft: Color(0x1AC96442),
    accentSoftStrong: Color(0x33C96442),
    onAccent: Colors.white,
    border: Color(0x173D3929),
    borderStrong: Color(0x293D3929),
    hover: Color(0x0D3D3929),
    active: Color(0x143D3929),
    danger: Color(0xFFB5412F),
    brightness: Brightness.light,
  );

  static const night = dark;
}

class AppFonts {
  static const String ui = 'Microsoft YaHei';
  static const List<String> uiFallback = ['PingFang SC', 'Noto Sans CJK SC', 'Segoe UI', 'sans-serif'];

  static const String serif = 'Songti SC';
  static const List<String> serifFallback = ['SimSun', 'STSong', 'Noto Serif CJK SC', 'Georgia', 'serif'];

  static const String kai = 'Kaiti SC';
  static const List<String> kaiFallback = ['KaiTi', 'STKaiti', 'Noto Serif CJK SC', 'serif'];

  static const String mono = 'Consolas';
  static const List<String> monoFallback = ['Cascadia Code', 'Menlo', 'monospace'];
}

/// 圆角：小控件 8 / 卡片 12 / 大块 18
class Radiuses {
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 18;
}

/// 侧栏宽度与内容区留白
const double sidebarWidth = 224;
const double contentPadding = 30;
