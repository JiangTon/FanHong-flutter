/// 主界面外壳：左侧导航 + 内容区 + 窗口控制（无边框窗口）。
library;

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/desktop_window.dart';
import '../data/repositories/bookshelf_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../data/sources/fanqie/account_api.dart';
import '../features/about/about_dialog.dart';
import '../features/bookshelf/bookshelf_page.dart';
import '../features/discover/discover_page.dart';
import '../features/drama/drama_page.dart';
import '../features/downloads/downloads_page.dart';
import '../features/login/login_dialog.dart';
import '../features/search/search_page.dart';
import '../features/settings/settings_sheet.dart';
import '../ui/theme/app_theme.dart';
import '../ui/theme/tokens.dart';
import '../ui/widgets/common.dart';
import 'navigation.dart';

class ShellPage extends StatefulWidget {
  const ShellPage({super.key});

  @override
  State<ShellPage> createState() => _ShellPageState();
}

class _ShellPageState extends State<ShellPage> {
  int _index = 0;

  static const _items = [
    (icon: Icons.explore_outlined, activeIcon: Icons.explore, label: '发现'),
    (icon: Icons.movie_outlined, activeIcon: Icons.movie, label: '短剧'),
    (icon: Icons.search, activeIcon: Icons.search, label: '搜索'),
    (icon: Icons.menu_book_outlined, activeIcon: Icons.menu_book, label: '书架'),
    (icon: Icons.download_outlined, activeIcon: Icons.download, label: '下载'),
  ];

  /// 全局 Ctrl/⌘ + K 跳到搜索
  bool _onKey(KeyEvent e) {
    if (e is! KeyDownEvent) return false;
    final hk = HardwareKeyboard.instance;
    final mod = hk.isControlPressed || hk.isMetaPressed;
    if (mod && e.logicalKey == LogicalKeyboardKey.keyK) {
      shellTab.value = ShellTabs.search;
      return true;
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    _index = shellTab.value;
    shellTab.addListener(_syncTab);
    HardwareKeyboard.instance.addHandler(_onKey);
    // 登录态恢复后再刷新一次云书架
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await AccountApi.instance.getUser();
      if (mounted) await context.read<BookshelfRepository>().load();
    });
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    shellTab.removeListener(_syncTab);
    super.dispose();
  }

  void _syncTab() {
    if (mounted && shellTab.value != _index) setState(() => _index = shellTab.value);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final shelfCount = context.watch<BookshelfRepository>().items.length;
    return Scaffold(
      backgroundColor: c.bgPrimary,
      body: Row(
        children: [
          _Sidebar(
            index: _index,
            shelfCount: shelfCount,
            onSelect: (i) => shellTab.value = i,
          ),
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(contentPadding, 38, contentPadding, 0),
                    child: IndexedStack(
                      index: _index,
                      children: const [
                        DiscoverPage(),
                        DramaPage(),
                        SearchPage(),
                        BookshelfPage(),
                        DownloadsPage(),
                      ],
                    ),
                  ),
                ),
                // 顶部拖动条：窗口无标题栏时用来移动窗口
                if (Platform.isWindows || Platform.isLinux)
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 118,
                    height: 34,
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onPanStart: (_) => DesktopWindow.startDragging(),
                      onDoubleTap: DesktopWindow.toggleMaximize,
                    ),
                  ),
                if (Platform.isWindows || Platform.isLinux)
                  const Positioned(top: 6, right: 10, child: WindowButtons()),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Sidebar extends StatefulWidget {
  const _Sidebar({required this.index, required this.onSelect, required this.shelfCount});

  final int index;
  final ValueChanged<int> onSelect;
  final int shelfCount;

  @override
  State<_Sidebar> createState() => _SidebarState();
}

class _SidebarState extends State<_Sidebar> {
  bool _accountHover = false;

  Future<void> _login() async {
    await showLoginDialog(context);
    if (mounted) await context.read<BookshelfRepository>().load();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final settings = context.watch<SettingsRepository>();
    final account = AccountApi.instance;
    final user = account.user;
    return Container(
      width: sidebarWidth,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [c.bgPrimary, c.bgSecondary],
        ),
        border: Border(right: BorderSide(color: c.border)),
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Column(
            children: [
              // 顶部留白兼作拖动区
              GestureDetector(
                behavior: HitTestBehavior.translucent,
                onPanStart: Platform.isWindows || Platform.isLinux ? (_) => DesktopWindow.startDragging() : null,
                child: SizedBox(
                  height: Platform.isMacOS ? 62 : 54,
                  child: Padding(
                    padding: EdgeInsets.only(left: 22, top: Platform.isMacOS ? 24 : 14),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(9),
                          child: Image.asset(
                            'assets/icon/logo_256.png',
                            width: 26,
                            height: 26,
                            fit: BoxFit.contain,
                            filterQuality: FilterQuality.medium,
                          ),
                        ),
                        const SizedBox(width: 9),
                        Text(
                          '番红',
                          style: serifStyle(size: 15, color: c.textPrimary, weight: FontWeight.w600, letterSpacing: 0.3),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  children: [
                    for (var i = 0; i < _ShellPageState._items.length; i++)
                      _NavItem(
                        icon: _ShellPageState._items[i].icon,
                        activeIcon: _ShellPageState._items[i].activeIcon,
                        label: _ShellPageState._items[i].label,
                        active: widget.index == i,
                        // 按 label 匹配，增删页签也不会错位
                        badge: _ShellPageState._items[i].label == '书架' ? widget.shelfCount : null,
                        onTap: () => widget.onSelect(i),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                child: Column(
                  children: [
                    MouseRegion(
                      cursor: SystemMouseCursors.click,
                      onEnter: (_) => setState(() => _accountHover = true),
                      onExit: (_) => setState(() => _accountHover = false),
                      child: GestureDetector(
                        onTap: user == null ? _login : () => _showAccountMenu(user.name),
                        child: CustomPaint(
                          painter: _DashedBorderPainter(
                            color: _accountHover ? c.accent : c.borderStrong,
                            radius: 10,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
                            child: Row(
                              children: [
                                Container(
                                  width: 22,
                                  height: 22,
                                  decoration: BoxDecoration(
                                    color: c.bgCardAlt,
                                    shape: BoxShape.circle,
                                    border: Border.all(color: c.border),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: user?.avatar.isNotEmpty == true
                                      ? Image.network(
                                          user!.avatar,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, __, ___) =>
                                              Icon(Icons.person_outline, size: 13, color: c.textSecondary),
                                        )
                                      : Icon(Icons.person_outline, size: 13, color: c.textSecondary),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    user?.name ?? '登录番茄账号',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: uiStyle(
                                      size: 11.5,
                                      color: _accountHover && user == null ? c.accent : c.textSecondary,
                                    ),
                                  ),
                                ),
                                if (user?.isVip == true)
                                  Container(
                                    margin: const EdgeInsets.only(left: 4),
                                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                    decoration: BoxDecoration(color: c.accentSoft, borderRadius: BorderRadius.circular(4)),
                                    child: Text('VIP', style: uiStyle(size: 9, weight: FontWeight.w700, color: c.accent)),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        IconAction(
                          icon: switch (settings.appearance) {
                            Appearance.system => Icons.brightness_auto_outlined,
                            Appearance.light => Icons.light_mode_outlined,
                            Appearance.dark => Icons.dark_mode_outlined,
                          },
                          tooltip: '外观：${settings.appearanceLabel}',
                          onPressed: settings.cycleAppearance,
                          size: 30,
                        ),
                        IconAction(
                          icon: Icons.tune,
                          tooltip: '设置',
                          onPressed: () => showSettingsSheet(context),
                          size: 30,
                        ),
                        const Spacer(),
                        IconAction(
                          icon: Icons.info_outline,
                          tooltip: '开源与关于',
                          onPressed: () => showAboutDialogBox(context),
                          size: 30,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showAccountMenu(String name) {
    showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(20, MediaQuery.sizeOf(context).height - 130, 200, 0),
      items: [
        PopupMenuItem<String>(enabled: false, child: Text(name, style: uiStyle(size: 12, color: context.colors.textSecondary))),
        const PopupMenuItem<String>(value: 'logout', child: Text('退出登录', style: TextStyle(fontSize: 13))),
      ],
    ).then((value) async {
      if (value == 'logout') {
        await AccountApi.instance.logout();
        if (mounted) await context.read<BookshelfRepository>().load();
      }
    });
  }
}

class _NavItem extends StatefulWidget {
  const _NavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.active,
    required this.onTap,
    this.badge,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool active;
  final VoidCallback onTap;
  final int? badge;

  @override
  State<_NavItem> createState() => _NavItemState();
}

class _NavItemState extends State<_NavItem> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final color = widget.active ? c.accent : (_hover ? c.textPrimary : c.textSecondary);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              margin: const EdgeInsets.only(bottom: 3),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              decoration: BoxDecoration(
                color: widget.active ? c.bgCard : (_hover ? c.hover : Colors.transparent),
                borderRadius: BorderRadius.circular(10),
                boxShadow: widget.active ? c.shadowSm : null,
              ),
              child: Row(
                children: [
                  Icon(widget.active ? widget.activeIcon : widget.icon, size: 17, color: color),
                  const SizedBox(width: 11),
                  Text(
                    widget.label,
                    style: uiStyle(
                      size: 13.5,
                      color: color,
                      weight: widget.active ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                  if (widget.badge != null && widget.badge! > 0) ...[
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                      decoration: BoxDecoration(color: widget.active ? c.accent : c.borderStrong, borderRadius: BorderRadius.circular(20)),
                      child: Text(
                        '${widget.badge}',
                        style: monoStyle(size: 9.5, weight: FontWeight.w700, color: widget.active ? c.onAccent : c.textSecondary),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            // 选中态左侧竖条，贴着侧栏边缘
            if (widget.active)
              Positioned(
                left: -14,
                top: 6,
                bottom: 9,
                child: Container(
                  width: 3,
                  decoration: BoxDecoration(
                    color: c.accent,
                    borderRadius: const BorderRadius.only(topRight: Radius.circular(3), bottomRight: Radius.circular(3)),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 虚线描边的 RRect（登录占位用，和原型里的 dashed 边框一致）
class _DashedBorderPainter extends CustomPainter {
  _DashedBorderPainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(
        Rect.fromLTWH(0.5, 0.5, size.width - 1, size.height - 1),
        Radius.circular(radius),
      ));
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        const dash = 4.0;
        const gap = 3.5;
        canvas.drawPath(metric.extractPath(distance, math.min(distance + dash, metric.length)), paint);
        distance += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter old) => old.color != color || old.radius != radius;
}

/// 自定义窗口按钮（Windows / Linux 无边框窗口）
class WindowButtons extends StatelessWidget {
  const WindowButtons({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Row(
      children: [
        _button(context, Icons.remove, c.textSecondary, DesktopWindow.minimize),
        _button(context, Icons.crop_square, c.textSecondary, DesktopWindow.toggleMaximize),
        _button(context, Icons.close, c.textSecondary, DesktopWindow.close, danger: true),
      ],
    );
  }

  Widget _button(BuildContext context, IconData icon, Color color, VoidCallback onTap, {bool danger = false}) {
    final colors = context.colors;
    return _HoverIconButton(
      icon: icon,
      color: color,
      hoverColor: danger ? const Color(0xFFC0392B) : colors.hover,
      hoverIcon: danger ? Colors.white : colors.textPrimary,
      onTap: onTap,
    );
  }
}

class _HoverIconButton extends StatefulWidget {
  const _HoverIconButton({
    required this.icon,
    required this.color,
    required this.hoverColor,
    required this.hoverIcon,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final Color hoverColor;
  final Color hoverIcon;
  final VoidCallback onTap;

  @override
  State<_HoverIconButton> createState() => _HoverIconButtonState();
}

class _HoverIconButtonState extends State<_HoverIconButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 100),
          width: 30,
          height: 26,
          margin: const EdgeInsets.only(left: 2),
          decoration: BoxDecoration(
            color: _hover ? widget.hoverColor : Colors.transparent,
            borderRadius: BorderRadius.circular(7),
          ),
          child: Icon(widget.icon, size: 14, color: _hover ? widget.hoverIcon : widget.color),
        ),
      ),
    );
  }
}
