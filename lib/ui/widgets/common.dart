/// 通用组件：按钮、封面、书卡、骨架屏、空状态、标签页。
library;

import 'package:flutter/material.dart';

import '../../data/models/book.dart';
import '../theme/app_theme.dart';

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
    final Color bg;
    final Color fg;
    final BorderSide side;
    switch (widget.kind) {
      case AppButtonKind.primary:
        bg = !enabled ? c.accent.withValues(alpha: 0.5) : (_hover ? c.accentHover : c.accent);
        fg = c.onAccent;
        side = BorderSide.none;
      case AppButtonKind.secondary:
        bg = _hover && enabled ? c.hover : Colors.transparent;
        fg = enabled ? c.textPrimary : c.textSecondary.withValues(alpha: 0.5);
        side = BorderSide(color: c.border);
      case AppButtonKind.ghost:
        bg = _hover && enabled ? c.hover : Colors.transparent;
        fg = enabled ? c.textSecondary : c.textSecondary.withValues(alpha: 0.5);
        side = BorderSide.none;
    }
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.busy)
          SizedBox(
            width: 13,
            height: 13,
            child: CircularProgressIndicator(strokeWidth: 1.6, color: fg),
          )
        else if (widget.icon != null)
          Icon(widget.icon, size: 15, color: fg),
        if (widget.icon != null || widget.busy) const SizedBox(width: 6),
        Text(widget.label, style: TextStyle(color: fg, fontSize: widget.dense ? 12.5 : 13.5)),
      ],
    );
    final button = MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: enabled ? widget.onPressed : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: EdgeInsets.symmetric(horizontal: widget.dense ? 12 : 18, vertical: widget.dense ? 7 : 10),
          decoration: BoxDecoration(color: bg, border: side == BorderSide.none ? null : Border.fromBorderSide(side), borderRadius: BorderRadius.circular(8)),
          child: content,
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
    final color = widget.active ? c.accent : c.textSecondary;
    final button = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onPressed,
        child: Container(
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(color: _hover ? c.hover : Colors.transparent, borderRadius: BorderRadius.circular(8)),
          child: Icon(widget.icon, size: 17, color: color),
        ),
      ),
    );
    return widget.tooltip == null ? button : Tooltip(message: widget.tooltip!, child: button);
  }
}

// ------------------------------------------------------------------ 封面
class BookCover extends StatelessWidget {
  const BookCover({
    super.key,
    this.url = '',
    this.title = '',
    this.radius = 8,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
  });

  final String url;
  final String title;
  final double radius;
  final BoxFit fit;
  final double? width;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget fallback = Container(
      color: c.bgCard,
      alignment: Alignment.center,
      child: Text(
        title.isEmpty ? '书' : title.characters.first,
        style: serifStyle(size: 22, color: c.textSecondary.withValues(alpha: 0.7)),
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
                    progress == null ? child : Container(color: c.bgCard),
              ),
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
  });

  final Book book;
  final VoidCallback? onTap;

  /// 右上角角标：离线 / 百分比
  final Widget? badge;
  final String? subtitle;
  final Widget? trailing;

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
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          transform: Matrix4.translationValues(0, _hover ? -4 : 0, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  AspectRatio(
                    aspectRatio: 3 / 4,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(9),
                        boxShadow: [
                          BoxShadow(color: Colors.black.withValues(alpha: _hover ? 0.18 : 0.10), blurRadius: _hover ? 18 : 8, offset: const Offset(0, 4)),
                        ],
                      ),
                      child: BookCover(url: widget.book.cover, title: widget.book.title, radius: 9),
                    ),
                  ),
                  if (widget.badge != null) Positioned(top: 8, right: 8, child: widget.badge!),
                  if (widget.trailing != null) Positioned(top: 6, left: 6, child: widget.trailing!),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                widget.book.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: serifStyle(size: 13.5, color: c.textPrimary),
              ),
              const SizedBox(height: 2),
              Text(
                widget.subtitle ?? widget.book.author,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, color: c.textSecondary),
              ),
            ],
          ),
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
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                AspectRatio(
                  aspectRatio: 3 / 4,
                  child: AnimatedScale(
                    scale: _hover ? 1.02 : 1,
                    duration: const Duration(milliseconds: 220),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        boxShadow: [
                          BoxShadow(color: Colors.black.withValues(alpha: 0.22), blurRadius: 16, offset: const Offset(0, 8)),
                        ],
                      ),
                      child: BookCover(url: widget.book.cover, title: widget.book.title, radius: 10),
                    ),
                  ),
                ),
                Positioned(
                  top: 8,
                  left: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: widget.no <= 3 ? c.accent : Colors.black.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Text(
                      '${widget.no}',
                      style: TextStyle(color: widget.no <= 3 ? c.onAccent : Colors.white.withValues(alpha: 0.94), fontSize: 11.5, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              widget.book.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: serifStyle(size: 13.5, color: c.textPrimary, height: 1.45),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Flexible(
                  child: Text(
                    widget.book.author,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, color: c.textSecondary.withValues(alpha: 0.85)),
                  ),
                ),
                if (meta != null) ...[
                  const SizedBox(width: 6),
                  Container(width: 2, height: 2, decoration: BoxDecoration(color: c.textSecondary.withValues(alpha: 0.5), shape: BoxShape.circle)),
                  const SizedBox(width: 6),
                  Text(meta, style: TextStyle(fontSize: 11.5, color: c.textSecondary.withValues(alpha: 0.85))),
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
  const Skeleton({super.key, required this.width, required this.height, this.radius = 6});

  final double width;
  final double height;
  final double radius;

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return FadeTransition(
      opacity: Tween<double>(begin: 0.45, end: 0.9).animate(_controller),
      child: Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(color: c.bgCard, borderRadius: BorderRadius.circular(widget.radius)),
      ),
    );
  }
}

class BookGridSkeleton extends StatelessWidget {
  const BookGridSkeleton({super.key, this.count = 12, this.minWidth = 150});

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
          crossAxisSpacing: 20,
          mainAxisSpacing: 24,
          childAspectRatio: 0.52,
        ),
        itemBuilder: (context, i) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Expanded(child: Skeleton(width: double.infinity, height: double.infinity, radius: 9)),
            const SizedBox(height: 10),
            Skeleton(width: 90, height: 12),
            const SizedBox(height: 6),
            Skeleton(width: 56, height: 10),
          ],
        ),
      );
    });
  }
}

// ------------------------------------------------------------------ 空状态
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.title, this.description, this.action});

  final String title;
  final String? description;
  final Widget? action;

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
              Icon(Icons.auto_stories_outlined, size: 38, color: c.textSecondary.withValues(alpha: 0.38)),
              const SizedBox(height: 16),
              Text(title, textAlign: TextAlign.center, style: TextStyle(fontSize: 14.5, color: c.textPrimary)),
              if (description != null) ...[
                const SizedBox(height: 8),
                Text(description!, textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: c.textSecondary, height: 1.7)),
              ],
              if (action != null) ...[const SizedBox(height: 18), action!],
            ],
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ 标签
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
    final bg = widget.active ? c.accentSoft : (_hover ? c.hover : c.bgSecondary);
    final fg = widget.active ? c.accent : c.textSecondary;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: widget.active ? Colors.transparent : c.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(widget.label, style: TextStyle(fontSize: 12.5, color: fg, fontWeight: widget.active ? FontWeight.w600 : FontWeight.w400)),
              if (widget.count != null && widget.count! > 0) ...[
                const SizedBox(width: 5),
                Text('${widget.count}', style: TextStyle(fontSize: 11, color: fg.withValues(alpha: 0.75))),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// 下划线 tab（榜单页用）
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
                style: TextStyle(
                  fontSize: 13.5,
                  color: active ? c.textPrimary : c.textSecondary,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w400,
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

// ------------------------------------------------------------------ 提示
void showToast(BuildContext context, String message, {bool error = false}) {
  final c = context.colors;
  final overlay = Overlay.of(context, rootOverlay: true);
  final entry = OverlayEntry(
    builder: (context) => Positioned(
      bottom: 56,
      left: 0,
      right: 0,
      child: IgnorePointer(
        child: Center(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 160),
            builder: (context, v, child) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, (1 - v) * 8), child: child)),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 520),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: c.textPrimary,
                borderRadius: BorderRadius.circular(10),
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.18), blurRadius: 18, offset: const Offset(0, 6))],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(error ? Icons.error_outline : Icons.check_circle_outline, size: 15, color: error ? const Color(0xFFFF9A8A) : c.bgPrimary),
                  const SizedBox(width: 8),
                  Flexible(child: Text(message, style: TextStyle(fontSize: 12.5, color: c.bgPrimary))),
                ],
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
