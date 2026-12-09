/// 设置面板：外观、阅读、备份与恢复、WebDAV、存储路径。
///
/// 版式照规范走：左侧一列章节导航（选中项用奶油重色块 + 珊瑚左竖条），
/// 右侧是内容区，每节一张奶油卡片。比一列长滚动好找，也更像桌面应用。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_info.dart';
import '../../core/platform.dart';
import '../../core/storage/paths.dart';
import '../../data/repositories/settings_repository.dart';
import '../../data/services/backup_service.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/widgets/common.dart';
import '../about/about_dialog.dart';
import 'storage_section.dart';

Future<void> showSettingsSheet(BuildContext context) async {
  await showDialog<void>(
    context: context,
    builder: (context) => const _SettingsDialog(),
  );
}

/// 设置分区
enum _Section { appearance, backup, webdav, storage, about }

class _SettingsDialog extends StatefulWidget {
  const _SettingsDialog();

  @override
  State<_SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends State<_SettingsDialog> {
  late final TextEditingController _url;
  late final TextEditingController _user;
  late final TextEditingController _password;
  late final TextEditingController _folder;
  bool _busy = false;
  _Section _section = _Section.appearance;

  static const _labels = {
    _Section.appearance: (label: '外观与阅读', icon: Icons.palette_outlined),
    _Section.backup: (label: '备份与恢复', icon: Icons.archive_outlined),
    _Section.webdav: (label: 'WebDAV 备份', icon: Icons.cloud_outlined),
    _Section.storage: (label: '数据目录', icon: Icons.folder_outlined),
    _Section.about: (label: '关于', icon: Icons.info_outline),
  };

  @override
  void initState() {
    super.initState();
    final dav = SettingsRepository.instance.webdav;
    _url = TextEditingController(text: dav.url);
    _user = TextEditingController(text: dav.username);
    _password = TextEditingController(text: dav.password);
    _folder = TextEditingController(text: dav.folder);
  }

  @override
  void dispose() {
    _url.dispose();
    _user.dispose();
    _password.dispose();
    _folder.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action, String okMessage) async {
    setState(() => _busy = true);
    try {
      await action();
      if (mounted) showToast(context, okMessage);
    } catch (e) {
      if (mounted) showToast(context, '$e'.replaceFirst('HttpError: ', ''), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  WebDavConfig get _config => WebDavConfig(
        url: _url.text.trim(),
        username: _user.text.trim(),
        password: _password.text,
        folder: _folder.text.trim().isEmpty ? 'FanqieStory' : _folder.text.trim(),
      );

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Dialog(
      backgroundColor: c.bgPrimary,
      insetPadding: const EdgeInsets.all(40),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radiuses.xl),
        side: BorderSide(color: c.border),
      ),
      child: SizedBox(
        width: 720,
        height: 580,
        child: Row(
          children: [
            // 左：章节导航
            Container(
              width: 186,
              decoration: BoxDecoration(
                color: c.bgSecondary,
                border: Border(right: BorderSide(color: c.border)),
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(Radiuses.xl),
                  bottomLeft: Radius.circular(Radiuses.xl),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 20, 12, 14),
                    child: Text(
                      '设置',
                      style: serifStyle(size: 19, weight: FontWeight.w600, color: c.textPrimary, letterSpacing: -0.3),
                    ),
                  ),
                  for (final s in _Section.values)
                    _SectionItem(
                      label: _labels[s]!.label,
                      icon: _labels[s]!.icon,
                      active: _section == s,
                      onTap: () => setState(() => _section = s),
                    ),
                  const Spacer(),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 0, 14, 16),
                    child: Text(
                      '$appName $appVersion',
                      style: monoStyle(size: 10, color: c.textTertiary),
                    ),
                  ),
                ],
              ),
            ),
            // 右：内容
            Expanded(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 16, 12, 10),
                    child: Row(
                      children: [
                        Text(
                          _labels[_section]!.label,
                          style: serifStyle(size: 15, weight: FontWeight.w600, color: c.textPrimary),
                        ),
                        const Spacer(),
                        IconAction(icon: Icons.close, tooltip: '关闭', onPressed: () => Navigator.of(context).pop()),
                      ],
                    ),
                  ),
                  Divider(height: 1, color: c.border),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(24, 18, 24, 22),
                      children: switch (_section) {
                        _Section.appearance => _appearanceSection(c),
                        _Section.backup => _backupSection(c),
                        _Section.webdav => _webdavSection(c),
                        _Section.storage => _storageSection(c),
                        _Section.about => _aboutSection(c),
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _appearanceSection(AppColors c) {
    final settings = context.watch<SettingsRepository>();
    return [
      CardBox(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _label('外观', c),
            const SizedBox(height: 4),
            Text('深色主题下正文与卡片会自动换一套配色', style: uiStyle(size: 11, color: c.textTertiary)),
            const SizedBox(height: 14),
            SegControl(
              options: const ['跟随系统', '浅色', '深色'],
              index: Appearance.values.indexOf(settings.appearance),
              onChanged: (i) => settings.setAppearance(Appearance.values[i]),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      CardBox(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _label('阅读设置', c),
            const SizedBox(height: 4),
            Text(
              '字号、行距、翻页方式、字体与阅读主题在阅读页顶栏的「Aa」里调整，改动会立即生效并记住。',
              style: uiStyle(size: 11.5, height: 1.8, color: c.textTertiary),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: c.bgCardAlt,
                    borderRadius: BorderRadius.circular(Radiuses.sm),
                  ),
                  child: Center(
                    child: Text('Aa', style: serifStyle(size: 15, weight: FontWeight.w600, color: c.textSecondary)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    '阅读页右上角找这个按钮',
                    style: uiStyle(size: 11.5, color: c.textTertiary),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _backupSection(AppColors c) {
    return [
      CardBox(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _label('备份与恢复', c),
            const SizedBox(height: 4),
            Text('书架、书签、阅读进度、设置与离线记录会打包成一个 zip，放在数据目录的 exports 下。',
                style: uiStyle(size: 11, height: 1.8, color: c.textTertiary)),
            const SizedBox(height: 14),
            Wrap(
              spacing: 9,
              runSpacing: 9,
              children: [
                AppButton(
                  label: '备份到文件',
                  kind: AppButtonKind.primary,
                  icon: Icons.archive_outlined,
                  busy: _busy,
                  onPressed: () => _run(() async {
                    final f = await BackupService.createLocalBackup();
                    if (mounted) showToast(context, '已备份到 ${f.path}');
                  }, '备份完成'),
                ),
                AppButton(
                  label: '打开备份目录',
                  icon: Icons.folder_open_outlined,
                  onPressed: () => openInExplorer(AppPaths.instance.exportsDir.path),
                ),
              ],
            ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _webdavSection(AppColors c) {
    return [
      CardBox(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _label('WebDAV 备份', c),
            const SizedBox(height: 4),
            Text('填写坚果云、Nextcloud 等服务地址即可把备份传到云端；上传前会先创建目录。',
                style: uiStyle(size: 11, height: 1.8, color: c.textTertiary)),
            const SizedBox(height: 14),
            _field('服务器地址', _url, 'https://dav.jianguoyun.com/dav/'),
            const SizedBox(height: 9),
            Row(
              children: [
                Expanded(child: _field('用户名', _user, '')),
                const SizedBox(width: 10),
                Expanded(child: _field('密码 / 应用密码', _password, '', obscure: true)),
              ],
            ),
            const SizedBox(height: 9),
            _field('备份目录', _folder, 'FanqieStory'),
            const SizedBox(height: 14),
            Wrap(
              spacing: 9,
              runSpacing: 9,
              children: [
                AppButton(
                  label: '保存配置',
                  onPressed: () async {
                    await context.read<SettingsRepository>().updateWebDav(_config);
                    if (mounted) showToast(context, '已保存 WebDAV 配置');
                  },
                ),
                AppButton(
                  label: '备份并上传',
                  kind: AppButtonKind.primary,
                  icon: Icons.cloud_upload_outlined,
                  busy: _busy,
                  onPressed: () => _run(() async {
                    final config = _config;
                    await context.read<SettingsRepository>().updateWebDav(config);
                    final file = await BackupService.createLocalBackup();
                    final remote = await BackupService.uploadWebDav(file, config);
                    if (mounted) showToast(context, '已上传到 $remote');
                  }, '上传完成'),
                ),
                AppButton(
                  label: '从云端恢复',
                  icon: Icons.cloud_download_outlined,
                  busy: _busy,
                  onPressed: () => _run(() async {
                    final config = SettingsRepository.instance.webdav;
                    final file = await BackupService.downloadWebDav(config);
                    final n = await BackupService.restoreLocalBackup(file);
                    if (mounted) showToast(context, '已从云端恢复 $n 个数据文件');
                  }, '恢复完成'),
                ),
              ],
            ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _storageSection(AppColors c) {
    return [
      CardBox(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _label('数据目录', c),
            const SizedBox(height: 10),
            const StorageSection(),
          ],
        ),
      ),
    ];
  }

  List<Widget> _aboutSection(AppColors c) {
    return [
      CardBox(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  '$appName $appVersion',
                  style: serifStyle(size: 17, weight: FontWeight.w600, color: c.textPrimary),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                  decoration: BoxDecoration(color: c.bgCardAlt, borderRadius: BorderRadius.circular(Radiuses.xs)),
                  child: Text('非官方', style: uiStyle(size: 9.5, color: c.textSecondary)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '阅读、离线下载与导出 · 跨平台桌面客户端。\n仅供个人学习与阅读使用，不存储、不分发任何小说内容，所有内容均直接向官方服务器请求。',
              style: uiStyle(size: 11.5, height: 1.85, color: c.textTertiary),
            ),
            const SizedBox(height: 14),
            AppButton(
              label: '查看开源信息与相关链接',
              icon: Icons.open_in_new,
              onPressed: () {
                Navigator.of(context).pop();
                showAboutDialogBox(context);
              },
            ),
          ],
        ),
      ),
    ];
  }

  Widget _label(String text, AppColors c) =>
      Text(text, style: serifStyle(size: 14.5, weight: FontWeight.w600, color: c.textPrimary, letterSpacing: -0.2));

  Widget _field(String label, TextEditingController controller, String hint, {bool obscure = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: uiStyle(size: 11, color: context.colors.textTertiary)),
        const SizedBox(height: 4),
        SizedBox(
          height: 38,
          child: TextField(
            controller: controller,
            obscureText: obscure,
            style: uiStyle(size: 12, color: context.colors.textPrimary),
            decoration: InputDecoration(hintText: hint, contentPadding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8)),
          ),
        ),
      ],
    );
  }
}

class _SectionItem extends StatefulWidget {
  const _SectionItem({required this.label, required this.icon, required this.active, required this.onTap});

  final String label;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;

  @override
  State<_SectionItem> createState() => _SectionItemState();
}

class _SectionItemState extends State<_SectionItem> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final fg = widget.active ? c.textPrimary : (_hover ? c.textPrimary : c.textSecondary);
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
              duration: const Duration(milliseconds: 120),
              margin: const EdgeInsets.fromLTRB(10, 0, 10, 2),
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              decoration: BoxDecoration(
                color: widget.active ? c.bgCard : (_hover ? c.hover : Colors.transparent),
                borderRadius: BorderRadius.circular(Radiuses.md),
                border: Border.all(color: widget.active ? c.border : Colors.transparent),
              ),
              child: Row(
                children: [
                  Icon(widget.icon, size: 15, color: widget.active ? c.accent : fg),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: uiStyle(size: 12.5, weight: widget.active ? FontWeight.w600 : FontWeight.w400, color: fg),
                    ),
                  ),
                ],
              ),
            ),
            if (widget.active)
              Positioned(
                left: 0,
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
