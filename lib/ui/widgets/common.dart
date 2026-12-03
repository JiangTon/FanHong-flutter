/// 通用组件：按钮、封面、书卡、分段控件、卡片、空状态、提示。
///
/// 视觉规则只有三条：卡片比背景亮、层次靠描边和极轻阴影、强调色只出现在
/// 主操作与选中态。改动界面时优先复用这里的件，别在页面里另起一套。
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../data/models/book.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';

// ------------------------------------------------------------------ 按钮
enum AppButtonKind { primary, secondary, ghost }

class AppButton extends StatefulWidget {
  const AppButton({
    super.key,
    required this.label,
    this.onPressed,
    this.kind = AppButtonKind.secondary,
    this.icon,
    this.dense = false,
    this.busy = false,
    this.tooltip,
  });

  final String label;
  final VoidCallback? onPressed;
  final AppButtonKind kind;
  final IconData? icon;
  final bool dense;
  final bool busy;
  final String? tooltip;

  @override
  State<AppButton> createState() => _AppButtonState();
}

class _AppButtonState extends State<AppButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final enabled = widget.onPressed != null && !widget.busy;
    final Color fg;
    final BoxDecoration decoration;
    switch (widget.kind) {
      case AppButtonKind.primary:
        fg = c.onAccent;
        decoration = BoxDecoration(
          gradient: enabled ? c.accentGradient : null,
          color: enabled ? null : c.accent.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(widget.dense ? Radiuses.sm : 9),
          boxShadow: enabled
              ? [
                  BoxShadow(color: c.accent.withValues(alpha: _hover ? 0.38 : 0.26), blurRadius: _hover ? 18 : 12, offset: Offset(0, _hover ? 6 : 3)),
                ]
              : null,
        );
      case AppButtonKind.secondary:
        fg = enabled ? c.textPrimary : c.textTertiary;
        decoration = BoxDecoration(
          color: c.bgCard,
          borderRadius: BorderRadius.circular(widget.dense ? Radiuses.sm : 9),
          border: Border.all(color: c.borderStrong),
          boxShadow: enabled && _hover ? c.shadowMd : c.shadowSm,
        );
      case AppButtonKind.ghost:
        fg = enabled ? c.textSecondary : c.textTertiary;
        decoration = BoxDecoration(
          color: _hover && enabled ? c.hover : Colors.transparent,
          borderRadius: BorderRadius.circular(widget.dense ? Radiuses.sm : 9),
        );
    }
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.busy)
          SizedBox(width: 13, height: 13, child: CircularProgressIndicator(strokeWidth: 1.6, color: fg))
        else if (widget.icon != null)
          Icon(widget.icon, size: widget.dense ? 13 : 15, color: fg),
        if (widget.icon != null || widget.busy) const SizedBox(width: 6),
        Text(
          widget.label,
          style: uiStyle(size: widget.dense ? 11.5 : 12.5, weight: FontWeight.w500, color: fg),
        ),
      ],
    );
    final button = MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: enabled ? widget.onPressed : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 130),
          height: widget.dense ? 28 : 34,
          padding: EdgeInsets.symmetric(horizontal: widget.dense ? 11 : 15),
          transform: Matrix4.translationValues(0, _hover && enabled ? -1 : 0, 0),
          decoration: decoration,
          child: Center(widthFactor: 1, heightFactor: 1, child: content),
        ),
      ),
    );
    return widget.tooltip == null ? button : Tooltip(message: widget.tooltip!, child: button);
  }
}

/// 只有图标的方形按钮
class IconAction extends StatefulWidget {
  const IconAction({super.key, required this.icon, this.onPressed, this.tooltip, this.active = false, this.size = 32});

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final bool active;
  final double size;

  @override
  State<IconAction> createState() => _IconActionState();
}

class _IconActionState extends State<IconAction> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final color = widget.active ? c.accent : (_hover ? c.textPrimary : c.textSecondary);
    final button = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(
            color: widget.active ? c.accentSoft : (_hover ? c.hover : Colors.transparent),
            borderRadius: BorderRadius.circular(Radiuses.sm),
          ),
          child: Icon(widget.icon, size: 16, color: color),
        ),
      ),
    );
    return widget.tooltip == null ? button : Tooltip(message: widget.tooltip!, child: button);
  }
}

// ------------------------------------------------------------------ 封面
/// 没有网图时的兜底封面：按书名哈希取一套渐变，把书名压在封面上。
/// 比灰块耐看，也让同一本书每次出现都长一个样。
const List<List<Color>> _coverPalettes = [
  [Color(0xFF3E5A6B), Color(0xFF1E2C36)],
  [Color(0xFF8E5A3C), Color(0xFF43281C)],
  [Color(0xFF4F6B4A), Color(0xFF22301F)],
  [Color(0xFF6B5478), Color(0xFF2C2233)],
  [Color(0xFFA56B4B), Color(0xFF5A3423)],
  [Color(0xFF3B4C63), Color(0xFF1B2430)],
  [Color(0xFF7A6A4E), Color(0xFF382F22)],
  [Color(0xFF5C4A52), Color(0xFF2A2026)],
  [Color(0xFF4A6B6B), Color(0xFF1F3030)],
  [Color(0xFF7B5A3F), Color(0xFF3A2A1C)],
];

List<Color> coverPalette(String seed) {
  if (seed.isEmpty) return _coverPalettes.first;
  var h = 0;
  for (final unit in seed.codeUnits) {
    h = (h * 31 + unit) & 0x7fffffff;
  }
  return _coverPalettes[h % _coverPalettes.length];
}

class BookCover extends StatelessWidget {
  const BookCover({
    super.key,
    this.url = '',
    this.title = '',
    this.author = '',
    this.radius = Radiuses.sm,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.showTitle = true,
    this.contentTopInset = 0,
  });

  final String url;
  final String title;
  final String author;
  final double radius;
  final BoxFit fit;
  final double? width;
  final double? height;

  /// 兜底封面是否把书名印上去（小缩略图关掉，字太密）
  final bool showTitle;

  /// 内容下移距离：封面左上角压了排名角标时，书名要避开
  final double contentTopInset;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final palette = coverPalette(title.isEmpty ? url : title);
    Widget fallback = Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: const Alignment(-0.6, -1), end: const Alignment(0.6, 1), colors: palette),
      ),
      padding: EdgeInsets.fromLTRB(9, 10 + contentTopInset, 9, 10),
      child: showTitle
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    title,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: serifStyle(size: 11.5, weight: FontWeight.w600, color: Colors.white, height: 1.5, letterSpacing: 0.6),
                  ),
                ),
                if (author.isNotEmpty)
                  Text(
                    author,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: uiStyle(size: 8.5, color: Colors.white.withValues(alpha: 0.78), letterSpacing: 0.6),
                  )
                else
                  const SizedBox.shrink(),
              ],
            )
          : Center(
              child: Text(
                title.isEmpty ? '书' : title.characters.first,
                style: serifStyle(size: 20, color: Colors.white.withValues(alpha: 0.86)),
              ),
            ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: width,
        height: height,
        child: url.isEmpty
            ? fallback
            : Image.network(
                url,
                fit: fit,
                errorBuilder: (_, __, ___) => fallback,
                loadingBuilder: (context, child, progress) =>
                    progress == null ? child : Container(color: c.bgCardAlt),
              ),
      ),
    );
  }
}

/// 给封面叠一层光泽：左上来光、右下压暗，和实体书受光一致
class CoverSheen extends StatelessWidget {
  const CoverSheen({super.key, required this.child, this.radius = Radiuses.sm});

  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          child,
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: const Alignment(-1, -1),
                    end: const Alignment(1, 1),
                    stops: const [0, 0.26, 1],
                    colors: [
                      Colors.white.withValues(alpha: 0.16),
                      Colors.white.withValues(alpha: 0),
                      Colors.black.withValues(alpha: 0.10),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ 书卡
class BookCard extends StatefulWidget {
  const BookCard({
    super.key,
    required this.book,
    this.onTap,
    this.badge,
    this.subtitle,
    this.trailing,
    this.aspectRatio = 2 / 3,
  });

  final Book book;
  final VoidCallback? onTap;

  /// 右上角角标：离线 / 百分比
  final Widget? badge;
  final String? subtitle;
  final Widget? trailing;
  final double aspectRatio;

  @override
  State<BookCard> createState() => _BookCardState();
}

class _BookCardState extends State<BookCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              transform: Matrix4.translationValues(0, _hover ? -3 : 0, 0),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(Radiuses.sm),
                boxShadow: _hover ? c.shadowMd : c.coverShadow,
              ),
              child: Stack(
                children: [
                  AspectRatio(
                    aspectRatio: widget.aspectRatio,
                    child: CoverSheen(
                      child: BookCover(url: widget.book.cover, title: widget.book.title, author: widget.book.author),
                    ),
                  ),
                  if (widget.trailing != null) Positioned(top: 6, left: 6, child: widget.trailing!),
                  if (widget.badge != null) Positioned(top: 6, right: 6, child: widget.badge!),
                ],
              ),
            ),
            const SizedBox(height: 9),
            Text(
              widget.book.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: uiStyle(size: 12.5, weight: FontWeight.w500, color: c.textPrimary),
            ),
            const SizedBox(height: 3),
            Text(
              widget.subtitle ?? widget.book.author,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: uiStyle(size: 11, color: c.textTertiary),
            ),
          ],
        ),
      ),
    );
  }
}

/// 榜单里的书卡：封面带排名角标，书名两行
class RankBookCard extends StatefulWidget {
  const RankBookCard({super.key, required this.book, required this.no, required this.onTap});

  final Book book;
  final int no;
  final VoidCallback onTap;

  @override
  State<RankBookCard> createState() => _RankBookCardState();
}

class _RankBookCardState extends State<RankBookCard> {
  bool _hover = false;

  String? get _readCount {
    final n = widget.book.readCount;
    if (n == null || n <= 0) return null;
    if (n >= 100000000) return '${(n / 100000000).toStringAsFixed(1).replaceAll('.0', '')} 亿人在读';
    if (n >= 10000) return '${(n / 10000).toStringAsFixed(1).replaceAll('.0', '')} 万人在读';
    return '$n 人在读';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final meta = _readCount;
    final top = widget.no <= 3;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              transform: Matrix4.translationValues(0, _hover ? -3 : 0, 0),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(Radiuses.sm),
                boxShadow: _hover ? c.shadowMd : c.coverShadow,
              ),
              child: Stack(
                children: [
                  AspectRatio(
                    aspectRatio: 2 / 3,
                    child: CoverSheen(
                      child: BookCover(
                        url: widget.book.cover,
                        title: widget.book.title,
                        author: widget.book.author,
                        contentTopInset: 24,
                      ),
                    ),
                  ),
                  Positioned(
                    top: 0,
                    left: 0,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                      decoration: BoxDecoration(
                        gradient: top ? c.accentGradient : null,
                        color: top ? null : Colors.black.withValues(alpha: 0.55),
                        borderRadius: const BorderRadius.only(
                          topLeft: Radius.circular(Radiuses.sm),
                          bottomRight: Radius.circular(Radiuses.sm),
                        ),
                      ),
                      child: Text(
                        '${widget.no}',
                        style: monoStyle(size: 10, weight: FontWeight.w700, color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 9),
            Text(
              widget.book.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: uiStyle(size: 12.5, weight: FontWeight.w500, color: c.textPrimary, height: 1.45),
            ),
            const SizedBox(height: 3),
            Row(
              children: [
                Flexible(
                  child: Text(
                    widget.book.author,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: uiStyle(size: 11, color: c.textTertiary),
                  ),
                ),
                if (meta != null) ...[
                  const SizedBox(width: 6),
                  Container(width: 2, height: 2, decoration: BoxDecoration(color: c.textTertiary, shape: BoxShape.circle)),
                  const SizedBox(width: 6),
                  Text(meta, style: uiStyle(size: 11, color: c.textTertiary)),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ 骨架屏
class Skeleton extends StatefulWidget {
  const Skeleton({super.key, required this.width, required this.height, this.radius = Radiuses.sm});

  final double width;
  final double height;
  final double radius;

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return FadeTransition(
      opacity: Tween<double>(begin: 0.5, end: 1).animate(_controller),
      child: Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(color: c.bgCardAlt, borderRadius: BorderRadius.circular(widget.radius)),
      ),
    );
  }
}

class BookGridSkeleton extends StatelessWidget {
  const BookGridSkeleton({super.key, this.count = 12, this.minWidth = 126});

  final int count;
  final double minWidth;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final columns = (constraints.maxWidth / (minWidth + 20)).floor().clamp(1, 12);
      return GridView.builder(
        padding: EdgeInsets.zero,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: count,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          crossAxisSpacing: 18,
          mainAxisSpacing: 22,
          childAspectRatio: 0.54,
        ),
        itemBuilder: (context, i) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Expanded(child: Skeleton(width: double.infinity, height: double.infinity)),
            const SizedBox(height: 10),
            const Skeleton(width: 90, height: 11),
            const SizedBox(height: 6),
            const Skeleton(width: 56, height: 9),
          ],
        ),
      );
    });
  }
}

// ------------------------------------------------------------------ 空状态
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.title, this.description, this.action, this.icon});

  final String title;
  final String? description;
  final Widget? action;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    // 居中而不是顶到左上角：空状态本来就没有内容，贴边会显得像没加载完。
    // 放在有界高度里（Expanded / 页面主体）时上下也居中；放进滚动列表时
    // Center 会退化成按内容高度撑开，不会撑出滚动区。
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(color: c.bgCardAlt, borderRadius: BorderRadius.circular(15)),
                child: Icon(icon ?? Icons.auto_stories_outlined, size: 24, color: c.textTertiary),
              ),
              const SizedBox(height: 16),
              Text(title, textAlign: TextAlign.center, style: uiStyle(size: 14, weight: FontWeight.w500, color: c.textPrimary)),
              if (description != null) ...[
                const SizedBox(height: 8),
                Text(description!, textAlign: TextAlign.center, style: uiStyle(size: 12, color: c.textTertiary, height: 1.75)),
              ],
              if (action != null) ...[const SizedBox(height: 18), action!],
            ],
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ 标签 / 分段
/// 胶囊筛选片（原型里的 .chip）
class PillTab extends StatefulWidget {
  const PillTab({super.key, required this.label, required this.active, required this.onTap, this.count});

  final String label;
  final bool active;
  final VoidCallback onTap;
  final int? count;

  @override
  State<PillTab> createState() => _PillTabState();
}

class _PillTabState extends State<PillTab> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final bg = widget.active ? c.accentSoft : (_hover ? c.bgCard : Colors.transparent);
    final fg = widget.active ? c.accent : (_hover ? c.textPrimary : c.textSecondary);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5.5),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: widget.active ? Colors.transparent : c.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.label,
                style: uiStyle(size: 12, weight: widget.active ? FontWeight.w600 : FontWeight.w400, color: fg),
              ),
              if (widget.count != null && widget.count! > 0) ...[
                const SizedBox(width: 5),
                Text('${widget.count}', style: monoStyle(size: 10.5, color: fg.withValues(alpha: 0.75))),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// 分段控件（原型里的 .seg）：一个浅槽里放几个选项，选中的浮起来
class SegControl extends StatelessWidget {
  const SegControl({super.key, required this.options, required this.index, required this.onChanged, this.dense = false});

  final List<String> options;
  final int index;
  final ValueChanged<int> onChanged;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: c.bgCardAlt,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < options.length; i++)
            _SegItem(
              label: options[i],
              active: i == index,
              dense: dense,
              onTap: () => onChanged(i),
            ),
        ],
      ),
    );
  }
}

class _SegItem extends StatefulWidget {
  const _SegItem({required this.label, required this.active, required this.onTap, this.dense = false});

  final String label;
  final bool active;
  final VoidCallback onTap;
  final bool dense;

  @override
  State<_SegItem> createState() => _SegItemState();
}

class _SegItemState extends State<_SegItem> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: EdgeInsets.symmetric(horizontal: widget.dense ? 10 : 13, vertical: widget.dense ? 4.5 : 6),
          decoration: BoxDecoration(
            color: widget.active ? c.bgCard : (_hover ? c.hover : Colors.transparent),
            borderRadius: BorderRadius.circular(7),
            boxShadow: widget.active
                ? [BoxShadow(color: Colors.black.withValues(alpha: c.isDark ? 0.3 : 0.07), blurRadius: 2, offset: const Offset(0, 1))]
                : null,
          ),
          child: Text(
            widget.label,
            style: uiStyle(
              size: widget.dense ? 11.5 : 12,
              weight: widget.active ? FontWeight.w600 : FontWeight.w400,
              color: widget.active ? c.textPrimary : c.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

/// 下划线 tab（保留给需要更轻的场景）
class UnderlineTab extends StatelessWidget {
  const UnderlineTab({super.key, required this.label, required this.active, required this.onTap});

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return InkWell(
      onTap: onTap,
      hoverColor: Colors.transparent,
      highlightColor: Colors.transparent,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 11, top: 2),
              child: Text(
                label,
                style: uiStyle(
                  size: 13,
                  color: active ? c.textPrimary : c.textSecondary,
                  weight: active ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              height: 2,
              width: active ? null : 0,
              constraints: const BoxConstraints(minWidth: 0),
              decoration: BoxDecoration(color: c.accent, borderRadius: BorderRadius.circular(1)),
            ),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ 版式零件
/// 页面标题：衬线大标题 + 右侧弱说明
class PageHeader extends StatelessWidget {
  const PageHeader({super.key, required this.title, this.subtitle, this.trailing});

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 6, 0, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(title, style: serifStyle(size: 25, weight: FontWeight.w600, color: c.textPrimary, letterSpacing: 0.5)),
              if (subtitle != null) ...[
                const SizedBox(height: 5),
                Text(subtitle!, style: uiStyle(size: 11.5, color: c.textTertiary)),
              ],
            ],
          ),
          const Spacer(),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// 区块标题：衬线小标题 + 计数
class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.trailing, this.padding = const EdgeInsets.only(top: 22, bottom: 12)});

  final String title;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: padding,
      child: Row(
        children: [
          Text(title, style: serifStyle(size: 17, weight: FontWeight.w600, color: c.textPrimary, letterSpacing: 0.3)),
          const Spacer(),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// 面板块：白卡片 + 发丝描边 + 极轻阴影
class CardBox extends StatelessWidget {
  const CardBox({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.radius = Radiuses.md});

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: c.bgCard,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: c.border),
        boxShadow: c.shadowSm,
      ),
      child: child,
    );
  }
}

/// 小标签（详情页题材）
class Tag extends StatelessWidget {
  const Tag(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(color: c.bgCardAlt, borderRadius: BorderRadius.circular(20)),
      child: Text(label, style: uiStyle(size: 10.5, color: c.textSecondary)),
    );
  }
}

/// 进度条：细、圆头、渐变
class ProgressBar extends StatelessWidget {
  const ProgressBar({super.key, required this.value, this.height = 4});

  final double value;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: Container(
        height: height,
        color: c.bgCardAlt,
        child: FractionallySizedBox(
          alignment: Alignment.centerLeft,
          widthFactor: value.clamp(0.0, 1.0),
          child: DecoratedBox(
            decoration: BoxDecoration(gradient: LinearGradient(colors: [c.accentLight, c.accent])),
          ),
        ),
      ),
    );
  }
}

/// 环形进度（阅读器右下）
class RingProgress extends StatelessWidget {
  const RingProgress({super.key, required this.value, this.size = 26, this.stroke = 2.5});

  final double value;
  final double size;
  final double stroke;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SizedBox(
      width: size,
      height: size,
      child: Transform.rotate(
        angle: -math.pi / 2,
        child: CustomPaint(painter: _RingPainter(value: value.clamp(0.0, 1.0), bg: c.borderStrong, fg: c.accent, stroke: stroke)),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.value, required this.bg, required this.fg, required this.stroke});

  final double value;
  final Color bg;
  final Color fg;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(stroke / 2, stroke / 2, size.width - stroke, size.height - stroke);
    final bgPaint = Paint()
      ..color = bg
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    final fgPaint = Paint()
      ..color = fg
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, math.pi * 2, false, bgPaint);
    if (value > 0) canvas.drawArc(rect, 0, math.pi * 2 * value, false, fgPaint);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.value != value || old.bg != bg || old.fg != fg;
}

// ------------------------------------------------------------------ 提示
void showToast(BuildContext context, String message, {bool error = false}) {
  final c = context.colors;
  final overlay = Overlay.of(context, rootOverlay: true);
  final entry = OverlayEntry(
    builder: (context) => Positioned(
      bottom: 30,
      left: 0,
      right: 0,
      child: IgnorePointer(
        child: Center(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 180),
            builder: (context, v, child) =>
                Opacity(opacity: v, child: Transform.translate(offset: Offset(0, (1 - v) * 10), child: child)),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 520),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
              decoration: BoxDecoration(
                color: error ? c.danger : c.textPrimary,
                borderRadius: BorderRadius.circular(10),
                boxShadow: c.shadowMd,
              ),
              child: Text(
                message,
                style: uiStyle(size: 12, color: c.bgPrimary),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  overlay.insert(entry);
  Future<void>.delayed(const Duration(milliseconds: 2400), () {
    try {
      entry.remove();
    } catch (_) {}
  });
}
