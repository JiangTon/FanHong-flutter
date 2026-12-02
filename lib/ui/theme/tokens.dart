/// 设计变量：暖调象牙白 / 暖炭灰，陶土橙强调色，书名与正文用衬线。
library;

import 'package:flutter/material.dart';

class AppColors {
  const AppColors({
    required this.bgPrimary,
    required this.bgSecondary,
    required this.bgCard,
    required this.textPrimary,
    required this.textSecondary,
    required this.accent,
    required this.accentHover,
    required this.accentSoft,
    required this.onAccent,
    required this.border,
    required this.hover,
    required this.active,
    required this.danger,
    required this.brightness,
  });

  final Color bgPrimary;
  final Color bgSecondary;
  final Color bgCard;
  final Color textPrimary;
  final Color textSecondary;
  final Color accent;
  final Color accentHover;
  final Color accentSoft;
  final Color onAccent;
  final Color border;
  final Color hover;
  final Color active;
  final Color danger;
  final Brightness brightness;

  static const light = AppColors(
    bgPrimary: Color(0xFFFAF9F5),
    bgSecondary: Color(0xFFF0EEE6),
    bgCard: Color(0xFFE8E6DC),
    textPrimary: Color(0xFF3D3929),
    textSecondary: Color(0xFF78766D),
    accent: Color(0xFFC96442),
    accentHover: Color(0xFFB4583A),
    accentSoft: Color(0x1FC96442),
    onAccent: Colors.white,
    border: Color(0xFFE3E0D5),
    hover: Color(0x0D3D3929),
    active: Color(0x143D3929),
    danger: Color(0xFFB5412F),
    brightness: Brightness.light,
  );

  static const dark = AppColors(
    bgPrimary: Color(0xFF262624),
    bgSecondary: Color(0xFF1F1E1D),
    bgCard: Color(0xFF30302E),
    textPrimary: Color(0xFFE8E6DC),
    textSecondary: Color(0xFF9C9A92),
    accent: Color(0xFFD97757),
    accentHover: Color(0xFFE38A6D),
    accentSoft: Color(0x29D97757),
    onAccent: Colors.white,
    border: Color(0xFF3A3936),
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
    bgCard: Color(0xFFE0DCD0),
    textPrimary: Color(0xFF3D3929),
    textSecondary: Color(0xFF78766D),
    accent: Color(0xFFC96442),
    accentHover: Color(0xFFB4583A),
    accentSoft: Color(0x1FC96442),
    onAccent: Colors.white,
    border: Color(0xFFDCD8CB),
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
}

/// 侧栏宽度与内容区留白
const double sidebarWidth = 220;
const double contentPadding = 32;
