/// 主界面外壳：左侧导航 + 内容区 + 窗口控制（无边框窗口）。
library;

import 'dart:io';

import 'package:flutter/material.dart';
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

class ShellPage extends StatefulWidget {
  const ShellPage({super.key});

  @override
  State<ShellPage> createState() => _ShellPageState();
}

class _ShellPageState extends State<ShellPage> {
  int _index = 0;

  static const _items = [
    (icon: Icons.explore_outlined, activeIcon: Icons.explore, label: '发现'),
    (icon: Icons.search, activeIcon: Icons.search, label: '搜索'),
    (icon: Icons.movie_outlined, activeIcon: Icons.movie, label: '短剧'),
    (icon: Icons.menu_book_outlined, activeIcon: Icons.menu_book, label: '书架'),
    (icon: Icons.download_outlined, activeIcon: Icons.download, label: '下载'),
  ];

  @override
  void initState() {
    super.initState();
    // 登录态恢复后再刷新一次云书架
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await AccountApi.instance.getUser();
      if (mounted) await context.read<BookshelfRepository>().load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      backgroundColor: c.bgPrimary,
      body: Row(
        children: [
          _Sidebar(index: _index, onSelect: (i) => setState(() => _index = i)),
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(contentPadding, 52, contentPadding, 0),
                    child: IndexedStack(
                      index: _index,
                      children: const [
                        DiscoverPage(),
                        SearchPage(),
                        DramaPage(),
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
                    right: 120,
                    height: 44,
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onPanStart: (_) => DesktopWindow.startDragging(),
                      onDoubleTap: DesktopWindow.toggleMaximize,
                    ),
                  ),
                if (Platform.isWindows || Platform.isLinux)
                  const Positioned(top: 8, right: 12, child: WindowButtons()),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Sidebar extends StatefulWidget {
  const _Sidebar({required this.index, required this.onSelect});

  final int index;
  final ValueChanged<int> onSelect;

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
        color: c.bgSecondary,
        border: Border(right: BorderSide(color: c.border)),
      ),
      child: Column(
        children: [
          // 顶部留白兼作拖动区
          GestureDetector(
            behavior: HitTestBehavior.translucent,
            onPanStart: Platform.isWindows || Platform.isLinux ? (_) => DesktopWindow.startDragging() : null,
            child: SizedBox(
              height: 56,
              child: Padding(
                padding: EdgeInsets.only(left: 22, top: Platform.isMacOS ? 22 : 18),
                child: Row(
                  children: [
                    Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: c.accent,
                        borderRadius: BorderRadius.circular(7),
                      ),
                      alignment: Alignment.center,
                      child: Text('番', style: TextStyle(color: c.onAccent, fontSize: 12, fontFamily: AppFonts.serif)),
                    ),
                    const SizedBox(width: 9),
                    Text('番茄故事', style: serifStyle(size: 14.5, color: c.textPrimary, weight: FontWeight.w600)),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                for (var i = 0; i < _ShellPageState._items.length; i++)
                  _NavItem(
                    icon: _ShellPageState._items[i].icon,
                    activeIcon: _ShellPageState._items[i].activeIcon,
                    label: _ShellPageState._items[i].label,
                    active: widget.index == i,
                    onTap: () => widget.onSelect(i),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Column(
              children: [
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  onEnter: (_) => setState(() => _accountHover = true),
                  onExit: (_) => setState(() => _accountHover = false),
                  child: GestureDetector(
                    onTap: user == null ? _login : () => _showAccountMenu(user.name),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: _accountHover ? c.hover : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 14,
                            backgroundColor: c.bgCard,
                            backgroundImage: user?.avatar.isNotEmpty == true ? NetworkImage(user!.avatar) : null,
                            child: user?.avatar.isNotEmpty == true
                                ? null
                                : Icon(Icons.person_outline, size: 16, color: c.textSecondary),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              user?.name ?? '登录番茄账号',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12.5, color: user == null ? c.textSecondary : c.textPrimary),
                            ),
                          ),
                          if (user?.isVip == true)
                            Container(
                              margin: const EdgeInsets.only(left: 4),
                              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                              decoration: BoxDecoration(color: c.accentSoft, borderRadius: BorderRadius.circular(4)),
                              child: Text('VIP', style: TextStyle(fontSize: 9, color: c.accent, fontWeight: FontWeight.w700)),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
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
                    ),
                    IconAction(
                      icon: Icons.tune,
                      tooltip: '设置',
                      onPressed: () => showSettingsSheet(context),
                    ),
                    const Spacer(),
                    IconAction(
                      icon: Icons.info_outline,
                      tooltip: '开源与关于',
                      onPressed: () => showAboutDialogBox(context),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showAccountMenu(String name) {
    showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(20, MediaQuery.sizeOf(context).height - 120, 200, 0),
      items: [
        PopupMenuItem<String>(enabled: false, child: Text(name, style: const TextStyle(fontSize: 12))),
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
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  State<_NavItem> createState() => _NavItemState();
}

class _NavItemState extends State<_NavItem> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final color = widget.active ? c.textPrimary : c.textSecondary;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          margin: const EdgeInsets.only(bottom: 2),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: widget.active ? c.active : (_hover ? c.hover : Colors.transparent),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              Icon(widget.active ? widget.activeIcon : widget.icon, size: 17, color: color),
              const SizedBox(width: 10),
              Text(
                widget.label,
                style: TextStyle(fontSize: 13.5, color: color, fontWeight: widget.active ? FontWeight.w600 : FontWeight.w400),
              ),
            ],
          ),
        ),
      ),
    );
  }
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
          height: 28,
          margin: const EdgeInsets.only(left: 2),
          decoration: BoxDecoration(
            color: _hover ? widget.hoverColor : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Icon(widget.icon, size: 14, color: _hover ? widget.hoverIcon : widget.color),
        ),
      ),
    );
  }
}
