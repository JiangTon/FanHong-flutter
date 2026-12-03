/// 主题装配与颜色扩展。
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
        bodyLarge: TextStyle(fontFamily: AppFonts.ui, fontFamilyFallback: AppFonts.uiFallback, fontSize: 13.5, height: 1.6, color: c.textPrimary),
        bodyMedium: TextStyle(fontFamily: AppFonts.ui, fontFamilyFallback: AppFonts.uiFallback, fontSize: 12.5, height: 1.65, color: c.textPrimary),
        bodySmall: TextStyle(fontFamily: AppFonts.ui, fontFamilyFallback: AppFonts.uiFallback, fontSize: 11.5, height: 1.6, color: c.textSecondary),
        labelLarge: TextStyle(fontFamily: AppFonts.ui, fontFamilyFallback: AppFonts.uiFallback, fontSize: 12.5, fontWeight: FontWeight.w500, color: c.textPrimary),
        titleMedium: TextStyle(fontFamily: AppFonts.serif, fontFamilyFallback: AppFonts.serifFallback, fontSize: 15, fontWeight: FontWeight.w600, color: c.textPrimary),
        titleLarge: TextStyle(fontFamily: AppFonts.serif, fontFamilyFallback: AppFonts.serifFallback, fontSize: 19, fontWeight: FontWeight.w600, color: c.textPrimary),
        headlineSmall: TextStyle(fontFamily: AppFonts.serif, fontFamilyFallback: AppFonts.serifFallback, fontSize: 23, fontWeight: FontWeight.w600, color: c.textPrimary),
        headlineMedium: TextStyle(fontFamily: AppFonts.serif, fontFamilyFallback: AppFonts.serifFallback, fontSize: 27, fontWeight: FontWeight.w600, color: c.textPrimary),
      );

  return base.copyWith(
    scaffoldBackgroundColor: c.bgPrimary,
    canvasColor: c.bgPrimary,
    cardColor: c.bgCard,
    dividerColor: c.border,
    shadowColor: const Color(0xFF3D3929).withValues(alpha: 0.14),
    colorScheme: ColorScheme.fromSeed(
      seedColor: c.accent,
      brightness: c.brightness,
      primary: c.accent,
      secondary: c.accentLight,
      surface: c.bgCard,
      onSurface: c.textPrimary,
    ),
    textTheme: textTheme,
    iconTheme: IconThemeData(color: c.textSecondary, size: 17),
    extensions: [AppColorsTheme(c)],
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    hoverColor: c.hover,
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: c.textPrimary, borderRadius: BorderRadius.circular(7)),
      textStyle: TextStyle(color: c.bgPrimary, fontSize: 11.5, fontFamily: AppFonts.ui),
      waitDuration: const Duration(milliseconds: 450),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStatePropertyAll(c.borderStrong),
      thickness: const WidgetStatePropertyAll(8),
      radius: const Radius.circular(8),
      crossAxisMargin: 2,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.bgCard,
      hintStyle: TextStyle(color: c.textTertiary, fontSize: 13),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radiuses.sm),
        borderSide: BorderSide(color: c.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radiuses.sm),
        borderSide: BorderSide(color: c.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radiuses.sm),
        borderSide: BorderSide(color: c.accent),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.bgCard,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radiuses.md), side: BorderSide(color: c.border)),
      titleTextStyle: TextStyle(
        fontFamily: AppFonts.serif,
        fontFamilyFallback: AppFonts.serifFallback,
        fontSize: 16,
        fontWeight: FontWeight.w600,
        color: c.textPrimary,
      ),
      contentTextStyle: TextStyle(fontFamily: AppFonts.ui, fontSize: 12.5, height: 1.7, color: c.textSecondary),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: c.bgCard,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      shadowColor: const Color(0xFF3D3929).withValues(alpha: 0.18),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: c.border),
      ),
      textStyle: TextStyle(fontFamily: AppFonts.ui, fontSize: 12.5, color: c.textPrimary),
    ),
    dividerTheme: DividerThemeData(color: c.border, thickness: 1, space: 1),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: c.accent, linearTrackColor: c.bgCardAlt, circularTrackColor: c.bgCardAlt),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : c.bgCard),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.accent : c.borderStrong),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      thumbIcon: const WidgetStatePropertyAll(Icon(null)),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: c.accent,
      inactiveTrackColor: c.bgCardAlt,
      thumbColor: Colors.white,
      overlayShape: SliderComponentShape.noOverlay,
      trackHeight: 4,
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: c.accent,
      selectionColor: c.accentSoftStrong,
      selectionHandleColor: c.accent,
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
  double size = 12.5,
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

/// 小标签：字距拉开的大写提示
TextStyle eyebrowStyle(Color color) =>
    uiStyle(size: 10.5, weight: FontWeight.w600, color: color, letterSpacing: 1.4);
