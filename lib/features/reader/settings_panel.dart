/// Aa 阅读设置面板：翻页方式、字号、行距、段距、缩进、版心宽度、字体、主题。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/models/library.dart';
import '../../data/repositories/settings_repository.dart';
import '../../ui/theme/tokens.dart';

const List<(double, String)> lineHeights = [(1.6, '紧凑'), (1.8, '标准'), (2.1, '宽松')];
const List<(double, String)> paraSpacings = [(0.3, '紧凑'), (0.6, '标准'), (1.0, '宽松')];
const List<(double, String)> pageWidths = [(600, '窄'), (720, '中'), (900, '宽')];
const List<(double, String)> comicWidths = [(0, '适应屏高'), (480, '窄'), (600, '中'), (720, '宽')];
const List<(ReaderFontId, String)> fonts = [
  (ReaderFontId.serif, '宋体'),
  (ReaderFontId.sans, '黑体'),
  (ReaderFontId.kai, '楷体'),
];
const List<(ReaderThemeId, String, Color)> themes = [
  (ReaderThemeId.auto, '跟随应用', Color(0xFFB9B4A5)),
  (ReaderThemeId.ivory, '象牙', Color(0xFFFAF9F5)),
  (ReaderThemeId.paper, '纸张', Color(0xFFF0EEE6)),
  (ReaderThemeId.night, '夜间', Color(0xFF262624)),
];

TextStyle readerFontStyle(ReaderSettings s, {Color? color, double? sizeFactor}) {
  final family = switch (s.fontFamily) {
    ReaderFontId.serif => AppFonts.serif,
    ReaderFontId.sans => AppFonts.ui,
    ReaderFontId.kai => AppFonts.kai,
  };
  final fallback = switch (s.fontFamily) {
    ReaderFontId.serif => AppFonts.serifFallback,
    ReaderFontId.sans => AppFonts.uiFallback,
    ReaderFontId.kai => AppFonts.kaiFallback,
  };
  return TextStyle(
    fontFamily: family,
    fontFamilyFallback: fallback,
    fontSize: s.fontSize * (sizeFactor ?? 1),
    height: s.lineHeight,
    color: color,
  );
}

/// 阅读页配色：漫画固定夜间；主题 auto 跟随应用
({Color bg, Color text, Color secondary, Color border, Color accent}) readerPalette(
  ReaderSettings settings,
  bool appDark, {
  bool comic = false,
}) {
  if (comic || settings.theme == ReaderThemeId.night || (settings.theme == ReaderThemeId.auto && appDark)) {
    return (
      bg: AppColors.night.bgPrimary,
      text: AppColors.night.textPrimary,
      secondary: AppColors.night.textSecondary,
      border: AppColors.night.border,
      accent: AppColors.night.accent,
    );
  }
  if (settings.theme == ReaderThemeId.paper) {
    return (
      bg: AppColors.paper.bgPrimary,
      text: AppColors.paper.textPrimary,
      secondary: AppColors.paper.textSecondary,
      border: AppColors.paper.border,
      accent: AppColors.paper.accent,
    );
  }
  return (
    bg: AppColors.ivory.bgPrimary,
    text: AppColors.ivory.textPrimary,
    secondary: AppColors.ivory.textSecondary,
    border: AppColors.ivory.border,
    accent: AppColors.ivory.accent,
  );
}

class SettingsPanel extends StatelessWidget {
  const SettingsPanel({super.key, required this.comic, required this.colors, this.onClose});

  final bool comic;
  final ({Color bg, Color text, Color secondary, Color border, Color accent}) colors;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsRepository>();
    final s = settings.reader;
    void update(ReaderSettings next) => settings.updateReader(next);

    Widget row(String label, Widget child) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(
            children: [
              SizedBox(width: 40, child: Text(label, style: TextStyle(fontSize: 12, color: colors.secondary))),
              Expanded(child: child),
            ],
          ),
        );

    Widget seg<T>(List<(T, String)> options, T value, ValueChanged<T> onChanged) {
      return Row(
        children: [
          for (final o in options)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: _SegChip(
                label: o.$2,
                active: o.$1 == value,
                colors: colors,
                onTap: () => onChanged(o.$1),
              ),
            ),
        ],
      );
    }

    return Container(
      width: 316,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: Color.alphaBlend(Colors.white.withValues(alpha: 0.62), colors.bg),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.border),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.22), blurRadius: 40, offset: const Offset(0, 16)),
          BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 4, offset: const Offset(0, 1)),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Text('阅读设置', style: TextStyle(fontSize: 12.5, color: colors.text, fontWeight: FontWeight.w600)),
              const Spacer(),
              if (onClose != null)
                GestureDetector(
                  onTap: onClose,
                  child: Icon(Icons.close, size: 15, color: colors.secondary),
                ),
            ],
          ),
          const SizedBox(height: 6),
          if (!comic) ...[
            row('翻页', seg(const [(ReadingMode.scroll, '滚动'), (ReadingMode.page, '翻页')], s.readingMode,
                (v) => update(s.copyWith(readingMode: v)))),
            row(
              '字号',
              Row(
                children: [
                  _StepperButton(
                    icon: Icons.remove,
                    colors: colors,
                    enabled: s.fontSize > 14,
                    onTap: () => update(s.copyWith(fontSize: s.fontSize - 1)),
                  ),
                  SizedBox(
                    width: 46,
                    child: Text('${s.fontSize.round()}', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: colors.text)),
                  ),
                  _StepperButton(
                    icon: Icons.add,
                    colors: colors,
                    enabled: s.fontSize < 28,
                    onTap: () => update(s.copyWith(fontSize: s.fontSize + 1)),
                  ),
                ],
              ),
            ),
            row('行距', seg(lineHeights, s.lineHeight, (v) => update(s.copyWith(lineHeight: v)))),
            row('段距', seg(paraSpacings, s.paraSpacing, (v) => update(s.copyWith(paraSpacing: v)))),
            row('缩进', seg(const [(true, '空两字'), (false, '顶格')], s.indent, (v) => update(s.copyWith(indent: v)))),
          ],
          row('宽度',
              comic
                  ? seg(comicWidths, s.comicWidth, (v) => update(s.copyWith(comicWidth: v)))
                  : seg(pageWidths, s.pageWidth, (v) => update(s.copyWith(pageWidth: v)))),
          if (!comic) ...[
            row('字体', seg(fonts, s.fontFamily, (v) => update(s.copyWith(fontFamily: v)))),
            row(
              '主题',
              Row(
                children: [
                  for (final t in themes)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: GestureDetector(
                        onTap: () => update(s.copyWith(theme: t.$1)),
                        child: Column(
                          children: [
                            Container(
                              width: 30,
                              height: 30,
                              decoration: BoxDecoration(
                                color: t.$3,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: s.theme == t.$1 ? colors.accent : colors.border,
                                  width: s.theme == t.$1 ? 2 : 1,
                                ),
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(t.$2, style: TextStyle(fontSize: 9.5, color: s.theme == t.$1 ? colors.accent : colors.secondary)),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SegChip extends StatelessWidget {
  const _SegChip({required this.label, required this.active, required this.onTap, required this.colors});

  final String label;
  final bool active;
  final VoidCallback onTap;
  final ({Color bg, Color text, Color secondary, Color border, Color accent}) colors;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: active ? colors.accent.withValues(alpha: 0.14) : Colors.transparent,
          border: Border.all(color: active ? Colors.transparent : colors.border),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(label, style: TextStyle(fontSize: 11.5, color: active ? colors.accent : colors.secondary)),
      ),
    );
  }
}

class _StepperButton extends StatelessWidget {
  const _StepperButton({required this.icon, required this.onTap, required this.enabled, required this.colors});

  final IconData icon;
  final VoidCallback onTap;
  final bool enabled;
  final ({Color bg, Color text, Color secondary, Color border, Color accent}) colors;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: Container(
        width: 26,
        height: 24,
        decoration: BoxDecoration(border: Border.all(color: colors.border), borderRadius: BorderRadius.circular(6)),
        child: Icon(icon, size: 13, color: enabled ? colors.secondary : colors.secondary.withValues(alpha: 0.35)),
      ),
    );
  }
}
