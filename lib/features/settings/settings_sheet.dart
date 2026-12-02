/// 设置面板：外观、备份与恢复、WebDAV、存储路径。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/platform.dart';
import '../../core/storage/paths.dart';
import '../../data/repositories/settings_repository.dart';
import '../../data/services/backup_service.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/widgets/common.dart';
import 'storage_section.dart';

Future<void> showSettingsSheet(BuildContext context) async {
  await showDialog<void>(
    context: context,
    builder: (context) => const _SettingsDialog(),
  );
}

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

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final settings = context.watch<SettingsRepository>();
    return Dialog(
      backgroundColor: c.bgPrimary,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: SizedBox(
        width: 620,
        height: 600,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 18, 16, 10),
              child: Row(
                children: [
                  Text('设置', style: serifStyle(size: 17, weight: FontWeight.w600, color: c.textPrimary)),
                  const Spacer(),
                  IconAction(icon: Icons.close, onPressed: () => Navigator.of(context).pop()),
                ],
              ),
            ),
            Divider(height: 1, color: c.border),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(24, 18, 24, 24),
                children: [
                  _label('外观', c),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      for (final mode in Appearance.values) ...[
                        PillTab(
                          label: switch (mode) {
                            Appearance.system => '跟随系统',
                            Appearance.light => '浅色',
                            Appearance.dark => '深色',
                          },
                          active: settings.appearance == mode,
                          onTap: () => settings.setAppearance(mode),
                        ),
                        const SizedBox(width: 8),
                      ],
                    ],
                  ),
                  const SizedBox(height: 22),
                  _label('阅读设置', c),
                  const SizedBox(height: 6),
                  Text('字号、行距、翻页方式、字体与阅读主题在阅读页右上角的「Aa」里调整，改动会立即生效并记住。',
                      style: TextStyle(fontSize: 11.5, height: 1.7, color: c.textSecondary)),
                  const SizedBox(height: 22),
                  _label('备份与恢复', c),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      AppButton(
                        label: '备份到文件',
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
                  const SizedBox(height: 22),
                  _label('WebDAV 备份', c),
                  const SizedBox(height: 6),
                  Text('填写坚果云、Nextcloud 等服务地址即可把备份传到云端；上传前会先创建目录。',
                      style: TextStyle(fontSize: 11.5, color: c.textSecondary)),
                  const SizedBox(height: 10),
                  _field('服务器地址', _url, 'https://dav.jianguoyun.com/dav/'),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(child: _field('用户名', _user, '')),
                      const SizedBox(width: 10),
                      Expanded(child: _field('密码 / 应用密码', _password, '', obscure: true)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _field('备份目录', _folder, 'FanqieStory'),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    children: [
                      AppButton(
                        label: '保存配置',
                        onPressed: () async {
                          await settings.updateWebDav(WebDavConfig(
                            url: _url.text.trim(),
                            username: _user.text.trim(),
                            password: _password.text,
                            folder: _folder.text.trim().isEmpty ? 'FanqieStory' : _folder.text.trim(),
                          ));
                          if (mounted) showToast(context, '已保存 WebDAV 配置');
                        },
                      ),
                      AppButton(
                        label: '备份并上传',
                        kind: AppButtonKind.primary,
                        icon: Icons.cloud_upload_outlined,
                        busy: _busy,
                        onPressed: () => _run(() async {
                          final config = WebDavConfig(
                            url: _url.text.trim(),
                            username: _user.text.trim(),
                            password: _password.text,
                            folder: _folder.text.trim().isEmpty ? 'FanqieStory' : _folder.text.trim(),
                          );
                          await settings.updateWebDav(config);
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
                          final config = settings.webdav;
                          final file = await BackupService.downloadWebDav(config);
                          final n = await BackupService.restoreLocalBackup(file);
                          if (mounted) showToast(context, '已从云端恢复 $n 个数据文件');
                        }, '恢复完成'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  _label('数据目录', c),
                  const SizedBox(height: 8),
                  const StorageSection(),
                  const SizedBox(height: 20),
                  Text(
                    '番茄故事 1.0.0 · 非官方客户端，仅供个人学习与阅读使用。\n不存储、不分发任何小说内容，所有内容均直接向官方服务器请求。',
                    style: TextStyle(fontSize: 10.5, height: 1.7, color: c.textSecondary.withValues(alpha: 0.8)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _label(String text, AppColors c) =>
      Text(text, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: c.textPrimary));

  Widget _field(String label, TextEditingController controller, String hint, {bool obscure = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 11, color: context.colors.textSecondary)),
        const SizedBox(height: 4),
        SizedBox(
          height: 38,
          child: TextField(
            controller: controller,
            obscureText: obscure,
            style: const TextStyle(fontSize: 12),
            decoration: InputDecoration(hintText: hint, contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8)),
          ),
        ),
      ],
    );
  }
}
