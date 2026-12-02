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
  final textTheme = base.textTheme.apply(
    fontFamily: AppFonts.ui,
    fontFamilyFallback: AppFonts.uiFallback,
    bodyColor: c.textPrimary,
    displayColor: c.textPrimary,
  );
  return base.copyWith(
    scaffoldBackgroundColor: c.bgPrimary,
    canvasColor: c.bgPrimary,
    dividerColor: c.border,
    colorScheme: ColorScheme.fromSeed(
      seedColor: c.accent,
      brightness: c.brightness,
      primary: c.accent,
      surface: c.bgPrimary,
    ),
    textTheme: textTheme.copyWith(
      headlineMedium: textTheme.headlineMedium?.copyWith(fontFamily: AppFonts.serif, fontFamilyFallback: AppFonts.serifFallback),
      headlineSmall: textTheme.headlineSmall?.copyWith(fontFamily: AppFonts.serif, fontFamilyFallback: AppFonts.serifFallback),
      titleLarge: textTheme.titleLarge?.copyWith(fontFamily: AppFonts.serif, fontFamilyFallback: AppFonts.serifFallback),
    ),
    extensions: [AppColorsTheme(c)],
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: c.textPrimary, borderRadius: BorderRadius.circular(6)),
      textStyle: TextStyle(color: c.bgPrimary, fontSize: 12, fontFamily: AppFonts.ui),
      waitDuration: const Duration(milliseconds: 500),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStatePropertyAll(c.border),
      thickness: const WidgetStatePropertyAll(6),
      radius: const Radius.circular(3),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.bgSecondary,
      hintStyle: TextStyle(color: c.textSecondary, fontSize: 13),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: c.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: c.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: c.accent),
      ),
    ),
  );
}

TextStyle serifStyle({
  double size = 14,
  FontWeight weight = FontWeight.w500,
  Color? color,
  double? height,
}) {
  return TextStyle(
    fontFamily: AppFonts.serif,
    fontFamilyFallback: AppFonts.serifFallback,
    fontSize: size,
    fontWeight: weight,
    color: color,
    height: height,
  );
}
