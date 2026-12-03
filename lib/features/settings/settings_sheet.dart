/// 设置面板：外观、备份与恢复、WebDAV、存储路径。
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
      backgroundColor: c.bgCard,
      insetPadding: const EdgeInsets.all(40),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: c.border),
      ),
      child: SizedBox(
        width: 640,
        height: 620,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 18, 14, 12),
              child: Row(
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('设置', style: serifStyle(size: 19, weight: FontWeight.w600, color: c.textPrimary)),
                      const SizedBox(height: 3),
                      Text('外观、备份、WebDAV 与数据目录', style: uiStyle(size: 11, color: c.textTertiary)),
                    ],
                  ),
                  const Spacer(),
                  IconAction(icon: Icons.close, tooltip: '关闭', onPressed: () => Navigator.of(context).pop()),
                ],
              ),
            ),
            Divider(height: 1, color: c.border),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                children: [
                  CardBox(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _label('外观', c),
                        const SizedBox(height: 4),
                        Text('深色主题下正文与卡片会自动换一套配色', style: uiStyle(size: 11, color: c.textTertiary)),
                        const SizedBox(height: 12),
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
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _label('阅读设置', c),
                        const SizedBox(height: 4),
                        Text(
                          '字号、行距、翻页方式、字体与阅读主题在阅读页顶栏的「Aa」里调整，改动会立即生效并记住。',
                          style: uiStyle(size: 11.5, height: 1.75, color: c.textTertiary),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  CardBox(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _label('备份与恢复', c),
                        const SizedBox(height: 4),
                        Text('书架、书签、阅读进度、设置与离线记录会打包成一个 zip', style: uiStyle(size: 11, color: c.textTertiary)),
                        const SizedBox(height: 12),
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
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  CardBox(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _label('WebDAV 备份', c),
                        const SizedBox(height: 4),
                        Text('填写坚果云、Nextcloud 等服务地址即可把备份传到云端；上传前会先创建目录。',
                            style: uiStyle(size: 11, height: 1.7, color: c.textTertiary)),
                        const SizedBox(height: 12),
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
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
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
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  CardBox(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _label('数据目录', c),
                        const SizedBox(height: 8),
                        const StorageSection(),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    '$appName $appVersion · 非官方客户端，仅供个人学习与阅读使用。\n不存储、不分发任何小说内容，所有内容均直接向官方服务器请求。',
                    style: uiStyle(size: 10.5, height: 1.75, color: c.textTertiary),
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
      Text(text, style: serifStyle(size: 14.5, weight: FontWeight.w600, color: c.textPrimary));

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
            style: const TextStyle(fontSize: 12),
            decoration: InputDecoration(hintText: hint, contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8)),
          ),
        ),
      ],
    );
  }
}
