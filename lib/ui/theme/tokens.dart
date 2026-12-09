/// 设计令牌：Claude / Anthropic 编辑风 —— 奶油纸面 + 陶土珊瑚。
///
/// 规范来源：`design/DESIGN-claude.md`（awesome-design-md 对 claude.com 的解析）。
/// 三条不能破的规则，改界面时先看这三条：
///
/// 1. **奶油画布是品牌**。底色永远是暖象牙（#faf9f5），不用纯白、不用冷灰。
/// 2. **层次靠色块，不靠阴影**。卡片比画布深一档（#efe9de），靠发丝描边与色阶
///    拉开层次；阴影只在「实体物件」上出现（书封、浮层）。
/// 3. **珊瑚只给主操作**。主按钮、选中态、个别强调字用它；大面积珊瑚只允许出现在
///    整块深色/珊瑚 callout 卡片上。任何装饰性上色都算跑偏。
///
/// 深色主题反过来：画布最暗，卡片亮一档，描边换成白色低透明度。
library;

import 'package:flutter/material.dart';

class AppColors {
  const AppColors({
    required this.bgPrimary,
    required this.bgSecondary,
    required this.bgCard,
    required this.bgCardAlt,
    required this.bgCardStrong,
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
    required this.borderSoft,
    required this.borderStrong,
    required this.hover,
    required this.active,
    required this.danger,
    required this.success,
    required this.warning,
    required this.teal,
    required this.amber,
    required this.surfaceDark,
    required this.surfaceDarkSoft,
    required this.surfaceDarkRaised,
    required this.onDark,
    required this.onDarkSoft,
    required this.brightness,
  });

  /// 页面底色 —— 奶油画布（`{colors.canvas}`）
  final Color bgPrimary;

  /// 次级底色：侧栏、分段控件的槽（`{colors.surface-soft}`）
  final Color bgSecondary;

  /// 卡片、面板、输入框（`{colors.surface-card}`，比画布深一档）
  final Color bgCard;

  /// 卡片内部的凹槽：进度条底、代码块底
  final Color bgCardAlt;

  /// 最重一档奶油：选中态筛选片、强调色块（`{colors.surface-cream-strong}`）
  final Color bgCardStrong;

  /// 正文墨色（`{colors.ink}` / `{colors.body}`）
  final Color textPrimary;
  final Color textSecondary;

  /// 更弱的一档：说明文字、时间、计数、脚注（`{colors.muted-soft}`）
  final Color textTertiary;

  final Color accent;
  final Color accentHover;

  /// 强调色的亮端：深色主题下用，浅色主题下用于 hover 字色
  final Color accentLight;

  /// 强调色 10% 底
  final Color accentSoft;

  /// 强调色 20% 底：选中片、进度槽
  final Color accentSoftStrong;

  final Color onAccent;

  /// 发丝分割线（`{colors.hairline}`）
  final Color border;

  /// 更淡的发丝：同一色块内部的分隔（`{colors.hairline-soft}`）
  final Color borderSoft;

  /// 稍重一档的描边：控件外框
  final Color borderStrong;

  final Color hover;
  final Color active;
  final Color danger;
  final Color success;
  final Color warning;
  final Color teal;
  final Color amber;

  /// 深色 callout 卡片（`{colors.surface-dark}`）—— 规范里的节奏切换块
  final Color surfaceDark;

  /// 深色卡片内部的浅底（`{colors.surface-dark-soft}`）
  final Color surfaceDarkSoft;

  /// 深色卡片上的浮起块（`{colors.surface-dark-elevated}`）
  final Color surfaceDarkRaised;

  /// 深色块上的文字（奶油白，回呼画布色）
  final Color onDark;

  /// 深色块上的次要文字
  final Color onDarkSoft;

  final Brightness brightness;

  bool get isDark => brightness == Brightness.dark;

  /// 主按钮悬停时往暗一档压，不做渐变（规范：无装饰性渐变）
  LinearGradient get accentGradient => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [accent, accent],
      );

  /// 规范里阴影极克制：卡片不加阴影，只有浮层与书封有。
  /// 这三档留给浮层、下拉、toast 用，别往卡片上贴。
  List<BoxShadow> get shadowSm => isDark
      ? const [BoxShadow(color: Color(0x66000000), blurRadius: 3, offset: Offset(0, 1))]
      : const [BoxShadow(color: Color(0x0F141413), blurRadius: 3, offset: Offset(0, 1))];

  List<BoxShadow> get shadowMd => isDark
      ? const [
          BoxShadow(color: Color(0x8C000000), blurRadius: 16, offset: Offset(0, 6)),
          BoxShadow(color: Color(0x40000000), blurRadius: 48, offset: Offset(0, 18)),
        ]
      : const [
          BoxShadow(color: Color(0x14141413), blurRadius: 12, offset: Offset(0, 4)),
          BoxShadow(color: Color(0x1F141413), blurRadius: 40, offset: Offset(0, 16)),
        ];

  List<BoxShadow> get shadowLg => isDark
      ? const [
          BoxShadow(color: Color(0xA6000000), blurRadius: 30, offset: Offset(0, 12)),
          BoxShadow(color: Color(0x99000000), blurRadius: 90, offset: Offset(0, 44)),
        ]
      : const [
          BoxShadow(color: Color(0x1F141413), blurRadius: 24, offset: Offset(0, 10)),
          BoxShadow(color: Color(0x33141413), blurRadius: 72, offset: Offset(0, 36)),
        ];

  /// 书封投影：规范里唯一的「物件阴影」，贴身、不发光。
  List<BoxShadow> get coverShadow => [
        BoxShadow(
          color: const Color(0xFF141413).withValues(alpha: isDark ? 0.55 : 0.13),
          blurRadius: 16,
          offset: const Offset(0, 7),
        ),
        BoxShadow(
          color: Colors.black.withValues(alpha: isDark ? 0.4 : 0.08),
          blurRadius: 2,
          offset: const Offset(0, 1),
        ),
      ];

  /// 深色卡片自己的投影：比通用浮层更实，像一块板子压在纸面上
  List<BoxShadow> get darkShadow => [
        BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.5 : 0.16), blurRadius: 18, offset: const Offset(0, 8)),
      ];

  /// 阅读器纸面
  Color get paperSurface => isDark ? const Color(0xFF1E1C19) : const Color(0xFFF7F4EC);
  Color get paperInk => isDark ? const Color(0xFFD8D4C8) : const Color(0xFF3A362B);

  /// 浅色 —— 规范默认态
  static const light = AppColors(
    bgPrimary: Color(0xFFFAF9F5),
    bgSecondary: Color(0xFFF5F0E8),
    bgCard: Color(0xFFEFE9DE),
    bgCardAlt: Color(0xFFE8E0D2),
    bgCardStrong: Color(0xFFE2DACA),
    textPrimary: Color(0xFF141413),
    textSecondary: Color(0xFF5C5A54),
    textTertiary: Color(0xFF8E8B82),
    accent: Color(0xFFCC785C),
    accentHover: Color(0xFFA9583E),
    accentLight: Color(0xFFE09C82),
    accentSoft: Color(0x1FCC785C),
    accentSoftStrong: Color(0x38CC785C),
    onAccent: Color(0xFFFFFFFF),
    border: Color(0xFFE6DFD8),
    borderSoft: Color(0xFFEBE6DF),
    borderStrong: Color(0xFFD6CDBF),
    hover: Color(0x0F141413),
    active: Color(0x17141413),
    danger: Color(0xFFC64545),
    success: Color(0xFF5DB872),
    warning: Color(0xFFD4A017),
    teal: Color(0xFF5DB8A6),
    amber: Color(0xFFE8A55A),
    surfaceDark: Color(0xFF181715),
    surfaceDarkSoft: Color(0xFF1F1E1B),
    surfaceDarkRaised: Color(0xFF252320),
    onDark: Color(0xFFFAF9F5),
    onDarkSoft: Color(0xFFA09D96),
    brightness: Brightness.light,
  );

  /// 深色：画布最暗，卡片亮一档，描边用白色低透明度
  static const dark = AppColors(
    bgPrimary: Color(0xFF131211),
    bgSecondary: Color(0xFF191816),
    bgCard: Color(0xFF1F1E1B),
    bgCardAlt: Color(0xFF272521),
    bgCardStrong: Color(0xFF2F2C27),
    textPrimary: Color(0xFFF2EFE7),
    textSecondary: Color(0xFFB5B1A6),
    textTertiary: Color(0xFF88847B),
    accent: Color(0xFFD97757),
    accentHover: Color(0xFFE89B7C),
    accentLight: Color(0xFFF0B29A),
    accentSoft: Color(0x2ED97757),
    accentSoftStrong: Color(0x4DD97757),
    onAccent: Color(0xFFFFFFFF),
    border: Color(0x1AFFFFFF),
    borderSoft: Color(0x0FFFFFFF),
    borderStrong: Color(0x2EFFFFFF),
    hover: Color(0x0FFFFFFF),
    active: Color(0x1AFFFFFF),
    danger: Color(0xFFE5796A),
    success: Color(0xFF6FCB84),
    warning: Color(0xFFE0B33C),
    teal: Color(0xFF6ECBB8),
    amber: Color(0xFFF0B978),
    surfaceDark: Color(0xFF0E0D0C),
    surfaceDarkSoft: Color(0xFF171614),
    surfaceDarkRaised: Color(0xFF221F1C),
    onDark: Color(0xFFFAF9F5),
    onDarkSoft: Color(0xFFA09D96),
    brightness: Brightness.dark,
  );

  /// 阅读器主题：象牙 / 纸张 / 夜间
  static const ivory = light;

  static const paper = AppColors(
    bgPrimary: Color(0xFFF0EDE4),
    bgSecondary: Color(0xFFE9E4D8),
    bgCard: Color(0xFFE3DCCC),
    bgCardAlt: Color(0xFFD9D1BE),
    bgCardStrong: Color(0xFFD2C9B4),
    textPrimary: Color(0xFF22201B),
    textSecondary: Color(0xFF5C5A54),
    textTertiary: Color(0xFF8E8B82),
    accent: Color(0xFFCC785C),
    accentHover: Color(0xFFA9583E),
    accentLight: Color(0xFFE09C82),
    accentSoft: Color(0x1FCC785C),
    accentSoftStrong: Color(0x38CC785C),
    onAccent: Color(0xFFFFFFFF),
    border: Color(0xFFD8CFBC),
    borderSoft: Color(0xFFDFD7C6),
    borderStrong: Color(0xFFC4B9A2),
    hover: Color(0x0F141413),
    active: Color(0x17141413),
    danger: Color(0xFFC64545),
    success: Color(0xFF5DB872),
    warning: Color(0xFFD4A017),
    teal: Color(0xFF5DB8A6),
    amber: Color(0xFFE8A55A),
    surfaceDark: Color(0xFF181715),
    surfaceDarkSoft: Color(0xFF1F1E1B),
    surfaceDarkRaised: Color(0xFF252320),
    onDark: Color(0xFFFAF9F5),
    onDarkSoft: Color(0xFFA09D96),
    brightness: Brightness.light,
  );

  static const night = dark;
}

/// 字体：显示用衬线（Copernicus / Tiempos 的中文替代是宋体族），
/// UI 与正文用人文无衬线。中英混排都走 fallback 栈，不额外打包字体。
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

/// 圆角：按规范的层级走 ——
/// 4 极小 / 6 小控件 / 8 按钮与输入 / 12 卡片 / 16 大容器 / pill 药丸
class Radiuses {
  static const double xs = 4;
  static const double sm = 6;
  static const double md = 8;
  static const double lg = 12;
  static const double xl = 16;
  static const double pill = 999;

  /// 文稿类图像（书封、短剧竖封面）单独一档：比控件松，比卡片紧
  static const double cover = 7;
}

/// 间距：基础单位 4
class Gaps {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
  static const double xxl = 48;
}

/// 侧栏宽度与内容区留白
const double sidebarWidth = 232;
const double contentPadding = 32;

/// 内容最大宽度：超宽屏时不让正文拉成一条线
const double contentMaxWidth = 1440;
