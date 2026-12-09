/// 主题装配与颜色扩展。
///
/// 排版分工照规范走：
/// - 显示级标题 → 衬线 `serifStyle`，字重 500-600、字距收紧
/// - UI 与正文 → 人文无衬线 `uiStyle`，正文 400
/// - 数字、热度、时长 → `monoStyle`（同族等宽数字，避免跳动）
/// - 小标签 → `eyebrowStyle`（大写、字距拉开，当分类词用）
library;

import 'package:flutter/material.dart';

import 'tokens.dart';

extension AppColorsContext on BuildContext {
  AppColors get colors => Theme.of(this).extension<AppColorsTheme>()!.colors;
}

class AppColorsTheme extends ThemeExtension<AppColorsTheme> {
  const AppColorsTheme(this.colors);

  final AppColors colors;

  @override
  ThemeExtension<AppColorsTheme> copyWith({AppColors? colors}) => AppColorsTheme(colors ?? this.colors);

  @override
  ThemeExtension<AppColorsTheme> lerp(ThemeExtension<AppColorsTheme>? other, double t) {
    if (other is! AppColorsTheme) return this;
    return AppColorsTheme(t < 0.5 ? colors : other.colors);
  }
}

ThemeData buildTheme(AppColors c) {
  final base = c.brightness == Brightness.dark ? ThemeData.dark() : ThemeData.light();
  final textTheme = base.textTheme
      .apply(
        fontFamily: AppFonts.ui,
        fontFamilyFallback: AppFonts.uiFallback,
        bodyColor: c.textPrimary,
        displayColor: c.textPrimary,
      )
      .copyWith(
        bodyLarge: TextStyle(fontFamily: AppFonts.ui, fontFamilyFallback: AppFonts.uiFallback, fontSize: 14, height: 1.6, color: c.textPrimary),
        bodyMedium: TextStyle(fontFamily: AppFonts.ui, fontFamilyFallback: AppFonts.uiFallback, fontSize: 13, height: 1.6, color: c.textPrimary),
        bodySmall: TextStyle(fontFamily: AppFonts.ui, fontFamilyFallback: AppFonts.uiFallback, fontSize: 11.5, height: 1.55, color: c.textSecondary),
        labelLarge: TextStyle(fontFamily: AppFonts.ui, fontFamilyFallback: AppFonts.uiFallback, fontSize: 13, fontWeight: FontWeight.w500, color: c.textPrimary),
        titleMedium: TextStyle(fontFamily: AppFonts.serif, fontFamilyFallback: AppFonts.serifFallback, fontSize: 15, fontWeight: FontWeight.w600, color: c.textPrimary),
        titleLarge: TextStyle(fontFamily: AppFonts.serif, fontFamilyFallback: AppFonts.serifFallback, fontSize: 20, fontWeight: FontWeight.w600, color: c.textPrimary),
        headlineSmall: TextStyle(fontFamily: AppFonts.serif, fontFamilyFallback: AppFonts.serifFallback, fontSize: 24, fontWeight: FontWeight.w600, color: c.textPrimary),
        headlineMedium: TextStyle(fontFamily: AppFonts.serif, fontFamilyFallback: AppFonts.serifFallback, fontSize: 28, fontWeight: FontWeight.w600, color: c.textPrimary),
      );

  return base.copyWith(
    scaffoldBackgroundColor: c.bgPrimary,
    canvasColor: c.bgPrimary,
    cardColor: c.bgCard,
    dividerColor: c.borderSoft,
    shadowColor: const Color(0xFF141413).withValues(alpha: 0.14),
    colorScheme: ColorScheme.fromSeed(
      seedColor: c.accent,
      brightness: c.brightness,
      primary: c.accent,
      onPrimary: c.onAccent,
      secondary: c.accentLight,
      surface: c.bgCard,
      onSurface: c.textPrimary,
      error: c.danger,
    ),
    textTheme: textTheme,
    iconTheme: IconThemeData(color: c.textSecondary, size: 17),
    extensions: [AppColorsTheme(c)],
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    hoverColor: c.hover,
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: c.textPrimary, borderRadius: BorderRadius.circular(Radiuses.sm)),
      textStyle: TextStyle(color: c.bgPrimary, fontSize: 11.5, fontFamily: AppFonts.ui, fontFamilyFallback: AppFonts.uiFallback),
      waitDuration: const Duration(milliseconds: 420),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStatePropertyAll(c.borderStrong),
      thickness: const WidgetStatePropertyAll(7),
      radius: const Radius.circular(7),
      crossAxisMargin: 2,
    ),
    // 输入框：奶油底 + 发丝边，聚焦只换描边变色加一圈 3px 珊瑚光晕
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.bgPrimary,
      hintStyle: TextStyle(color: c.textTertiary, fontSize: 13),
      contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radiuses.md),
        borderSide: BorderSide(color: c.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radiuses.md),
        borderSide: BorderSide(color: c.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radiuses.md),
        borderSide: BorderSide(color: c.accent),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.bgPrimary,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radiuses.lg), side: BorderSide(color: c.border)),
      titleTextStyle: TextStyle(
        fontFamily: AppFonts.serif,
        fontFamilyFallback: AppFonts.serifFallback,
        fontSize: 17,
        fontWeight: FontWeight.w600,
        color: c.textPrimary,
      ),
      contentTextStyle: TextStyle(fontFamily: AppFonts.ui, fontSize: 13, height: 1.7, color: c.textSecondary),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: c.bgPrimary,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      shadowColor: const Color(0xFF141413).withValues(alpha: 0.18),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radiuses.md),
        side: BorderSide(color: c.border),
      ),
      textStyle: TextStyle(fontFamily: AppFonts.ui, fontSize: 12.5, color: c.textPrimary),
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(c.bgPrimary),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radiuses.md), side: BorderSide(color: c.border)),
        ),
      ),
    ),
    dividerTheme: DividerThemeData(color: c.borderSoft, thickness: 1, space: 1),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: c.accent,
      linearTrackColor: c.bgCardAlt,
      circularTrackColor: c.bgCardAlt,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.onAccent : c.bgPrimary),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.accent : c.borderStrong),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      thumbIcon: const WidgetStatePropertyAll(Icon(null)),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: c.accent,
      inactiveTrackColor: c.bgCardAlt,
      thumbColor: c.bgPrimary,
      overlayShape: SliderComponentShape.noOverlay,
      trackHeight: 3,
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: c.accent,
      selectionColor: c.accentSoftStrong,
      selectionHandleColor: c.accent,
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: c.accent,
        textStyle: TextStyle(fontFamily: AppFonts.ui, fontSize: 12.5, fontWeight: FontWeight.w500),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radiuses.md)),
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      side: BorderSide(color: c.borderStrong),
      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.accent : Colors.transparent),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
    ),
  );
}

TextStyle serifStyle({
  double size = 14,
  FontWeight weight = FontWeight.w500,
  Color? color,
  double? height,
  double? letterSpacing,
}) {
  return TextStyle(
    fontFamily: AppFonts.serif,
    fontFamilyFallback: AppFonts.serifFallback,
    fontSize: size,
    fontWeight: weight,
    color: color,
    height: height,
    letterSpacing: letterSpacing,
  );
}

TextStyle uiStyle({
  double size = 13,
  FontWeight weight = FontWeight.w400,
  Color? color,
  double? height,
  double? letterSpacing,
}) {
  return TextStyle(
    fontFamily: AppFonts.ui,
    fontFamilyFallback: AppFonts.uiFallback,
    fontSize: size,
    fontWeight: weight,
    color: color,
    height: height,
    letterSpacing: letterSpacing,
  );
}

/// 数字对齐用：等宽数字（tabular figures），进度、章节号、时长不会左右跳。
/// 不指定另一种字体族——中文客户端里混排 mono 字体常常缺字，数字用同族等宽更稳。
TextStyle monoStyle({double size = 11, FontWeight weight = FontWeight.w500, Color? color}) {
  return TextStyle(
    fontFamily: AppFonts.ui,
    fontFamilyFallback: AppFonts.uiFallback,
    fontSize: size,
    fontWeight: weight,
    color: color,
    fontFeatures: const [FontFeature.tabularFigures()],
  );
}

/// 小标签：字距拉开的大写提示（规范里的 `caption-uppercase`）
TextStyle eyebrowStyle(Color color) =>
    uiStyle(size: 10.5, weight: FontWeight.w600, color: color, letterSpacing: 1.6);

/// 页面主标题（规范里的 display-sm）：衬线、负字距、字重不上 700
TextStyle displayStyle({
  double size = 26,
  FontWeight weight = FontWeight.w600,
  Color? color,
  double? letterSpacing,
}) {
  return serifStyle(size: size, weight: weight, color: color, height: 1.2, letterSpacing: letterSpacing ?? -0.4);
}
