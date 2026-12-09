/// 主界面外壳：左侧导航 + 内容区 + 窗口控制（无边框窗口）。
///
/// 布局照规范走：奶油画布当底，侧栏是**画布同色**（不切色块），
/// 靠一条发丝竖线跟内容区分开；导航选中态用一个奶油重色块 + 珊瑚左竖条。
/// 内容区顶部留一条隐形拖动条，右侧是自绘窗口按钮。
library;

import 'dart:io';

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
import '../features/search/palette.dart';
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
    (icon: Icons.explore_outlined, activeIcon: Icons.explore, label: '发现', hint: '榜单与分类'),
    (icon: Icons.movie_outlined, activeIcon: Icons.movie, label: '短剧', hint: '红果短剧'),
    (icon: Icons.search, activeIcon: Icons.search, label: '搜索', hint: '书名 / 链接'),
    (icon: Icons.menu_book_outlined, activeIcon: Icons.menu_book, label: '书架', hint: '在读与收藏'),
    (icon: Icons.download_outlined, activeIcon: Icons.download, label: '下载', hint: '离线与导出'),
  ];

  /// 全局快捷键：Ctrl/⌘+K 开命令面板，Ctrl/⌘+F 直接跳搜索页
  bool _onKey(KeyEvent e) {
    if (e is! KeyDownEvent) return false;
    final hk = HardwareKeyboard.instance;
    if (!(hk.isControlPressed || hk.isMetaPressed)) return false;
    if (e.logicalKey == LogicalKeyboardKey.keyK) {
      showCommandPalette(context);
      return true;
    }
    if (e.logicalKey == LogicalKeyboardKey.keyF) {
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
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: contentMaxWidth),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(contentPadding, 34, contentPadding, 0),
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
                  ),
                ),
                // 顶部拖动条：窗口无标题栏时用来移动窗口
                if (Platform.isWindows || Platform.isLinux)
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 118,
                    height: 32,
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onPanStart: (_) => DesktopWindow.startDragging(),
                      onDoubleTap: DesktopWindow.toggleMaximize,
                    ),
                  ),
                if (Platform.isWindows || Platform.isLinux)
                  const Positioned(top: 4, right: 8, child: WindowButtons()),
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
        // 侧栏与画布同色，只靠一条发丝竖线切分——规范里不做深色侧栏
        color: c.bgPrimary,
        border: Border(right: BorderSide(color: c.border)),
      ),
      child: Column(
        children: [
          // 顶部：品牌 + 拖动区
          GestureDetector(
            behavior: HitTestBehavior.translucent,
            onPanStart: Platform.isWindows || Platform.isLinux ? (_) => DesktopWindow.startDragging() : null,
            child: SizedBox(
              height: Platform.isMacOS ? 62 : 54,
              child: Padding(
                padding: EdgeInsets.only(left: 20, top: Platform.isMacOS ? 24 : 14),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(7),
                      child: Image.asset(
                        'assets/icon/logo_256.png',
                        width: 24,
                        height: 24,
                        fit: BoxFit.contain,
                        filterQuality: FilterQuality.medium,
                      ),
                    ),
                    const SizedBox(width: 9),
                    Text(
                      '番红',
                      style: serifStyle(size: 16, color: c.textPrimary, weight: FontWeight.w600, letterSpacing: 0.2),
                    ),
                    const SizedBox(width: 6),
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(
                        'v2.4',
                        style: monoStyle(size: 9, color: c.textTertiary),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          // 命令面板入口：长得像搜索框，点开是真的能搜
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: _PaletteHint(onTap: () => showCommandPalette(context)),
          ),
          const SizedBox(height: 14),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                for (var i = 0; i < _ShellPageState._items.length; i++)
                  _NavItem(
                    icon: _ShellPageState._items[i].icon,
                    activeIcon: _ShellPageState._items[i].activeIcon,
                    label: _ShellPageState._items[i].label,
                    hint: _ShellPageState._items[i].hint,
                    active: widget.index == i,
                    // 按 label 匹配，增删页签也不会错位
                    badge: _ShellPageState._items[i].label == '书架' ? widget.shelfCount : null,
                    onTap: () => widget.onSelect(i),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Column(
              children: [
                Divider(color: c.borderSoft, height: 17),
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  onEnter: (_) => setState(() => _accountHover = true),
                  onExit: (_) => setState(() => _accountHover = false),
                  child: GestureDetector(
                    onTap: user == null ? _login : () => _showAccountMenu(user.name),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 130),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                      decoration: BoxDecoration(
                        color: _accountHover ? c.bgCard : Colors.transparent,
                        borderRadius: BorderRadius.circular(Radiuses.md),
                        border: Border.all(color: _accountHover ? c.border : Colors.transparent),
                      ),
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
                              decoration: BoxDecoration(color: c.accentSoft, borderRadius: BorderRadius.circular(Radiuses.xs)),
                              child: Text('VIP', style: uiStyle(size: 9, weight: FontWeight.w700, color: c.accent)),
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
                      size: 29,
                    ),
                    IconAction(
                      icon: Icons.tune,
                      tooltip: '设置',
                      onPressed: () => showSettingsSheet(context),
                      size: 29,
                    ),
                    const Spacer(),
                    IconAction(
                      icon: Icons.info_outline,
                      tooltip: '开源与关于',
                      onPressed: () => showAboutDialogBox(context),
                      size: 29,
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
      position: RelativeRect.fromLTRB(16, MediaQuery.sizeOf(context).height - 132, sidebarWidth - 8, 0),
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

/// 侧栏里的命令面板入口
class _PaletteHint extends StatefulWidget {
  const _PaletteHint({required this.onTap});

  final VoidCallback onTap;

  @override
  State<_PaletteHint> createState() => _PaletteHintState();
}

class _PaletteHintState extends State<_PaletteHint> {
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
          duration: const Duration(milliseconds: 130),
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: _hover ? c.bgCard : Colors.transparent,
            borderRadius: BorderRadius.circular(Radiuses.md),
            border: Border.all(color: _hover ? c.borderStrong : c.border),
          ),
          child: Row(
            children: [
              Icon(Icons.search, size: 14, color: c.textTertiary),
              const SizedBox(width: 8),
              Expanded(
                child: Text('搜索与跳转', style: uiStyle(size: 11.5, color: c.textTertiary)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                decoration: BoxDecoration(
                  color: c.bgCardAlt,
                  borderRadius: BorderRadius.circular(Radiuses.xs),
                ),
                child: Text('Ctrl K', style: monoStyle(size: 9, color: c.textSecondary)),
              ),
            ],
          ),
        ),
      ),
    );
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
    this.hint,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool active;
  final VoidCallback onTap;
  final int? badge;
  final String? hint;

  @override
  State<_NavItem> createState() => _NavItemState();
}

class _NavItemState extends State<_NavItem> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final color = widget.active ? c.textPrimary : (_hover ? c.textPrimary : c.textSecondary);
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
              duration: const Duration(milliseconds: 130),
              margin: const EdgeInsets.only(bottom: 2),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: widget.active ? c.bgCard : (_hover ? c.hover : Colors.transparent),
                borderRadius: BorderRadius.circular(Radiuses.md),
                border: Border.all(color: widget.active ? c.border : Colors.transparent),
              ),
              child: Row(
                children: [
                  Icon(
                    widget.active ? widget.activeIcon : widget.icon,
                    size: 16.5,
                    color: widget.active ? c.accent : color,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: uiStyle(
                        size: 13,
                        color: color,
                        weight: widget.active ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                  ),
                  if (widget.badge != null && widget.badge! > 0) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5.5, vertical: 1),
                      decoration: BoxDecoration(
                        color: widget.active ? c.accent : c.bgCardAlt,
                        borderRadius: BorderRadius.circular(Radiuses.pill),
                      ),
                      child: Text(
                        '${widget.badge}',
                        style: monoStyle(size: 9.5, weight: FontWeight.w700, color: widget.active ? c.onAccent : c.textSecondary),
                      ),
                    ),
                  ] else if (widget.hint != null && !widget.active)
                    Opacity(
                      opacity: _hover ? 1 : 0,
                      child: Text(widget.hint!, style: uiStyle(size: 10, color: c.textTertiary)),
                    ),
                ],
              ),
            ),
            // 选中态左侧竖条，贴着侧栏边缘
            if (widget.active)
              Positioned(
                left: -12,
                top: 7,
                bottom: 9,
                child: Container(
                  width: 2.5,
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
      hoverColor: danger ? colors.danger : colors.hover,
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
            borderRadius: BorderRadius.circular(Radiuses.sm),
          ),
          child: Icon(widget.icon, size: 13.5, color: _hover ? widget.hoverIcon : widget.color),
        ),
      ),
    );
  }
}
