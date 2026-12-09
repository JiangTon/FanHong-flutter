/// 通用组件：按钮、封面、书卡、分段控件、卡片、空状态、提示。
///
/// 视觉规则只有三条（出自 `design/DESIGN-claude.md`），改界面时先对齐这三条：
///
/// 1. 画布是奶油色，卡片比画布**深一档**，靠色块拉开层次，不靠阴影。
/// 2. 珊瑚色只出现在主操作与选中态上。装饰性上色一律不用。
/// 3. 圆角按层级走：按钮 8、卡片 12、大容器 16、筛选片药丸。
///
/// 页面里优先复用这里的件，别另起一套。
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../data/models/book.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';

// ------------------------------------------------------------------ 按钮
enum AppButtonKind { primary, secondary, ghost, dark }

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
    final radius = BorderRadius.circular(widget.dense ? Radiuses.sm : Radiuses.md);

    final Color fg;
    final Color bg;
    final BorderSide side;
    switch (widget.kind) {
      case AppButtonKind.primary:
        fg = c.onAccent;
        bg = !enabled ? c.accent.withValues(alpha: 0.4) : (_hover ? c.accentHover : c.accent);
        side = BorderSide.none;
      case AppButtonKind.secondary:
        fg = enabled ? c.textPrimary : c.textTertiary;
        bg = _hover && enabled ? c.bgCardAlt : c.bgPrimary;
        side = BorderSide(color: _hover && enabled ? c.borderStrong : c.border);
      case AppButtonKind.ghost:
        fg = enabled ? c.textSecondary : c.textTertiary;
        bg = _hover && enabled ? c.hover : Colors.transparent;
        side = BorderSide.none;
      case AppButtonKind.dark:
        fg = enabled ? c.onDark : c.onDarkSoft;
        bg = _hover && enabled ? c.surfaceDarkRaised : c.surfaceDark;
        side = BorderSide.none;
    }

    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.busy)
          SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 1.6, color: fg))
        else if (widget.icon != null)
          Icon(widget.icon, size: widget.dense ? 13 : 14.5, color: fg),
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
          duration: const Duration(milliseconds: 120),
          height: widget.dense ? 28 : 34,
          padding: EdgeInsets.symmetric(horizontal: widget.dense ? 11 : 15),
          decoration: BoxDecoration(color: bg, borderRadius: radius, border: side == BorderSide.none ? null : Border.fromBorderSide(side)),
          child: Center(widthFactor: 1, heightFactor: 1, child: content),
        ),
      ),
    );
    return widget.tooltip == null ? button : Tooltip(message: widget.tooltip!, child: button);
  }
}

/// 只有图标的方形按钮
class IconAction extends StatefulWidget {
  const IconAction({
    super.key,
    required this.icon,
    this.onPressed,
    this.tooltip,
    this.active = false,
    this.size = 30,
    this.inverse = false,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final bool active;
  final double size;

  /// 深色块上用：底色换成白透明度
  final bool inverse;

  @override
  State<IconAction> createState() => _IconActionState();
}

class _IconActionState extends State<IconAction> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final base = widget.inverse ? c.onDarkSoft : c.textSecondary;
    final hoverFg = widget.inverse ? c.onDark : c.textPrimary;
    final color = widget.active ? c.accent : (_hover ? hoverFg : base);
    final hoverBg = widget.inverse ? Colors.white.withValues(alpha: 0.08) : c.hover;
    final button = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(
            color: widget.active ? c.accentSoft : (_hover ? hoverBg : Colors.transparent),
            borderRadius: BorderRadius.circular(Radiuses.sm),
          ),
          child: Icon(widget.icon, size: 15.5, color: color),
        ),
      ),
    );
    return widget.tooltip == null ? button : Tooltip(message: widget.tooltip!, child: button);
  }
}

// ------------------------------------------------------------------ 封面
/// 没有网图时的兜底封面：按书名哈希取一套渐变，把书名压在封面上。
/// 比灰块耐看，也让同一本书每次出现都长一个样。
/// 色板照规范走暖色系（墨蓝 / 赭石 / 苔绿 / 绛紫 / 陶土），不用荧光色。
const List<List<Color>> _coverPalettes = [
  [Color(0xFF3A5262), Color(0xFF17232B)],
  [Color(0xFF96603E), Color(0xFF44281A)],
  [Color(0xFF52694A), Color(0xFF212D1D)],
  [Color(0xFF6B5273), Color(0xFF2A2030)],
  [Color(0xFFA8694A), Color(0xFF57331F)],
  [Color(0xFF39495F), Color(0xFF171F29)],
  [Color(0xFF7C6B4E), Color(0xFF362D1F)],
  [Color(0xFF5D4A52), Color(0xFF271D23)],
  [Color(0xFF4A6A69), Color(0xFF1D2E2D)],
  [Color(0xFF7F5C40), Color(0xFF382719)],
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
    this.radius = Radiuses.cover,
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
                    style: serifStyle(size: 11.5, weight: FontWeight.w600, color: Colors.white, height: 1.5, letterSpacing: 0.5),
                  ),
                ),
                if (author.isNotEmpty)
                  Text(
                    author,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: uiStyle(size: 8.5, color: Colors.white.withValues(alpha: 0.78), letterSpacing: 0.5),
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
                // 加载中不铺灰块：书封位置空着比闪一个色块干净
                loadingBuilder: (context, child, progress) => progress == null ? child : Container(color: c.bgCardAlt),
              ),
      ),
    );
  }
}

/// 给封面叠一层光泽：左上来光、右下压暗，和实体书受光一致。
/// 规范里唯一的「物件阴影」思路，用在这里不越界。
class CoverSheen extends StatelessWidget {
  const CoverSheen({super.key, required this.child, this.radius = Radiuses.cover});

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
                    stops: const [0, 0.3, 1],
                    colors: [
                      Colors.white.withValues(alpha: 0.13),
                      Colors.white.withValues(alpha: 0),
                      Colors.black.withValues(alpha: 0.09),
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

/// 书封的统一外壳：圆角 + 贴身投影 + 悬停上浮。
/// 所有出现书封的地方都套这个，保证「同一本书在哪个页面都长得一样」。
class CoverFrame extends StatelessWidget {
  const CoverFrame({
    super.key,
    required this.child,
    this.hover = false,
    this.radius = Radiuses.cover,
  });

  final Widget child;
  final bool hover;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOut,
      transform: Matrix4.translationValues(0, hover ? -3 : 0, 0),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: hover ? c.shadowMd : c.coverShadow,
      ),
      child: child,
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
            CoverFrame(
              hover: _hover,
              child: Stack(
                children: [
                  AspectRatio(
                    aspectRatio: widget.aspectRatio,
                    child: CoverSheen(child: BookCover(url: widget.book.cover, title: widget.book.title, author: widget.book.author)),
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
            const SizedBox(height: 2),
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
            CoverFrame(
              hover: _hover,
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
                        color: top ? c.accent : Colors.black.withValues(alpha: 0.6),
                        borderRadius: const BorderRadius.only(
                          topLeft: Radius.circular(Radiuses.cover),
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
      opacity: Tween<double>(begin: 0.55, end: 1).animate(_controller),
      child: Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(color: c.bgCardAlt, borderRadius: BorderRadius.circular(widget.radius)),
      ),
    );
  }
}

class BookGridSkeleton extends StatelessWidget {
  const BookGridSkeleton({super.key, this.count = 12, this.minWidth = 128});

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
          mainAxisSpacing: 24,
          childAspectRatio: 0.52,
        ),
        itemBuilder: (context, i) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Expanded(child: Skeleton(width: double.infinity, height: double.infinity, radius: Radiuses.cover)),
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
  const EmptyState({
    super.key,
    required this.title,
    this.description,
    this.action,
    this.icon,
    this.secondaryAction,
  });

  final String title;
  final String? description;
  final Widget? action;
  final IconData? icon;
  final Widget? secondaryAction;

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
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: c.bgCard,
                  borderRadius: BorderRadius.circular(Radiuses.lg),
                  border: Border.all(color: c.border),
                ),
                child: Icon(icon ?? Icons.auto_stories_outlined, size: 23, color: c.textTertiary),
              ),
              const SizedBox(height: 18),
              Text(title, textAlign: TextAlign.center, style: serifStyle(size: 15.5, weight: FontWeight.w600, color: c.textPrimary)),
              if (description != null) ...[
                const SizedBox(height: 9),
                Text(description!, textAlign: TextAlign.center, style: uiStyle(size: 12, color: c.textTertiary, height: 1.8)),
              ],
              if (action != null || secondaryAction != null) ...[
                const SizedBox(height: 20),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [if (action != null) action!, if (secondaryAction != null) secondaryAction!],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ 标签 / 分段
/// 胶囊筛选片。
///
/// 规范里 `category-tab` 的用法：未选是透明底 + 次级字色，选中换成
/// 奶油重色块（`surface-cream-strong`）+ 墨色字。**选中不用珊瑚**，
/// 珊瑚留给真正的操作，否则一屏全是珊瑚就看不出主次了。
class PillTab extends StatefulWidget {
  const PillTab({
    super.key,
    required this.label,
    required this.active,
    required this.onTap,
    this.count,
    this.icon,
    this.accentActive = false,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;
  final int? count;
  final IconData? icon;

  /// 少数场景（顶部频道栏）才允许选中态用珊瑚
  final bool accentActive;

  @override
  State<PillTab> createState() => _PillTabState();
}

class _PillTabState extends State<PillTab> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final useAccent = widget.active && widget.accentActive;
    final Color bg;
    if (useAccent) {
      bg = c.accent;
    } else if (widget.active) {
      bg = c.bgCardStrong;
    } else if (_hover) {
      bg = c.hover;
    } else {
      bg = Colors.transparent;
    }
    final Color fg;
    if (useAccent) {
      fg = c.onAccent;
    } else if (widget.active) {
      fg = c.textPrimary;
    } else if (_hover) {
      fg = c.textPrimary;
    } else {
      fg = c.textSecondary;
    }

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 130),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5.5),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(Radiuses.pill),
            border: Border.all(color: widget.active || useAccent ? Colors.transparent : c.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.icon != null) ...[
                Icon(widget.icon, size: 12.5, color: fg),
                const SizedBox(width: 5),
              ],
              Text(
                widget.label,
                style: uiStyle(size: 12, weight: widget.active ? FontWeight.w600 : FontWeight.w400, color: fg),
              ),
              if (widget.count != null && widget.count! > 0) ...[
                const SizedBox(width: 5),
                Text('${widget.count}', style: monoStyle(size: 10.5, color: fg.withValues(alpha: 0.7))),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// 分段控件（规范里的 `pricing-tab` 思路）：一个浅槽里放几个选项，选中的浮起来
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
      padding: const EdgeInsets.all(2.5),
      decoration: BoxDecoration(
        color: c.bgCardAlt,
        borderRadius: BorderRadius.circular(Radiuses.pill),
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
          duration: const Duration(milliseconds: 140),
          padding: EdgeInsets.symmetric(horizontal: widget.dense ? 10 : 13, vertical: widget.dense ? 4.5 : 6),
          decoration: BoxDecoration(
            color: widget.active ? c.bgPrimary : (_hover ? c.hover : Colors.transparent),
            borderRadius: BorderRadius.circular(Radiuses.pill),
            boxShadow: widget.active
                ? [BoxShadow(color: Colors.black.withValues(alpha: c.isDark ? 0.34 : 0.08), blurRadius: 3, offset: const Offset(0, 1))]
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
/// 页面标题：衬线大标题（负字距）+ 右侧弱说明。
/// 规范里的 `display-sm`：字重 600、不上 700、靠字号而不是字重压场。
class PageHeader extends StatelessWidget {
  const PageHeader({super.key, required this.title, this.subtitle, this.trailing, this.leading});

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 4, 0, 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 12)],
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(title, style: displayStyle(size: 26, color: c.textPrimary, letterSpacing: -0.5)),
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
  const SectionHeader({
    super.key,
    required this.title,
    this.trailing,
    this.padding = const EdgeInsets.only(top: 24, bottom: 12),
    this.eyebrow,
  });

  final String title;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  /// 标题上方的一行小标签
  final String? eyebrow;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (eyebrow != null) ...[
                Text(eyebrow!, style: eyebrowStyle(c.textTertiary)),
                const SizedBox(height: 5),
              ],
              Text(title, style: serifStyle(size: 17.5, weight: FontWeight.w600, color: c.textPrimary, letterSpacing: -0.2)),
            ],
          ),
          const Spacer(),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// 面板块：奶油卡片 + 发丝描边，**不加阴影**（规范：层次靠色块）
class CardBox extends StatelessWidget {
  const CardBox({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = Radiuses.lg,
    this.dark = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;

  /// 切成规范里的深色 callout 卡片
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: dark ? c.surfaceDark : c.bgCard,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: dark ? Colors.white.withValues(alpha: 0.06) : c.border),
      ),
      child: dark ? Theme(data: Theme.of(context).copyWith(extensions: const []), child: child) : child,
    );
  }
}

/// 小标签（详情页题材）
class Tag extends StatelessWidget {
  const Tag(this.label, {super.key, this.accent = false});

  final String label;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
      decoration: BoxDecoration(
        color: accent ? c.accentSoft : Colors.transparent,
        borderRadius: BorderRadius.circular(Radiuses.pill),
        border: Border.all(color: accent ? Colors.transparent : c.borderStrong),
      ),
      child: Text(
        label,
        style: uiStyle(size: 10.5, weight: accent ? FontWeight.w600 : FontWeight.w400, color: accent ? c.accent : c.textSecondary),
      ),
    );
  }
}

/// 进度条：细、平头（不用发光渐变）
class ProgressBar extends StatelessWidget {
  const ProgressBar({super.key, required this.value, this.height = 3, this.color});

  final double value;
  final double height;
  final Color? color;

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
          child: DecoratedBox(decoration: BoxDecoration(color: color ?? c.accent)),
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
/// 轻提示。规范里的浮层语法：墨色板 + 大圆角，出现在底部居中。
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
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 9),
              decoration: BoxDecoration(
                color: error ? c.danger : c.textPrimary,
                borderRadius: BorderRadius.circular(Radiuses.md),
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
