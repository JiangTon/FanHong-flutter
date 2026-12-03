/// 开源与关于。
library;

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../ui/theme/app_theme.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/widgets/common.dart';

Future<void> showAboutDialogBox(BuildContext context) async {
  await showDialog<void>(
    context: context,
    builder: (context) {
      final c = context.colors;
      return Dialog(
        backgroundColor: c.bgCard,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: c.border),
        ),
        child: SizedBox(
          width: 480,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 24, 28, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        gradient: c.accentGradient,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: [BoxShadow(color: c.accent.withValues(alpha: 0.3), blurRadius: 12, offset: const Offset(0, 4))],
                      ),
                      alignment: Alignment.center,
                      child: Text('番', style: serifStyle(size: 22, color: c.onAccent)),
                    ),
                    const SizedBox(width: 14),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('番茄故事', style: serifStyle(size: 17, weight: FontWeight.w600, color: c.textPrimary)),
                        const SizedBox(height: 2),
                        Text('1.0.0 · 阅读、下载与导出', style: TextStyle(fontSize: 11.5, color: c.textSecondary)),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  '把桌面端的阅读体验与下载器的导出能力合成一个客户端：发现、搜索、书架、连续阅读、离线整本、'
                  'TXT / EPUB 导出、本地书导入与备份。界面基于 Flutter 重写，同一套代码可跨 Windows / macOS / Linux。',
                  style: TextStyle(fontSize: 12, height: 1.8, color: c.textSecondary),
                ),
                const SizedBox(height: 16),
                _section('参考的开源项目', c, [
                  ('fanqie-desktop', 'Tauri + React 桌面客户端，界面与接口实现参考', 'https://github.com/MoYiC6/fanqie-desktop'),
                  ('Fanqie-novel-Downloader', '跨平台下载与阅读客户端，导出与离线设计参考', 'https://github.com/POf-L/Fanqie-novel-Downloader'),
                ]),
                const SizedBox(height: 12),
                _section('免责声明', c, const []),
                Text(
                  '本项目为非官方第三方客户端，与番茄小说及北京字节跳动科技有限公司无任何关联。'
                  '不存储、不分发任何小说内容，所有数据均由使用者设备直接向官方服务器请求。'
                  '仅供个人学习与技术研究，请支持正版。',
                  style: TextStyle(fontSize: 11, height: 1.7, color: c.textSecondary.withValues(alpha: 0.85)),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    AppButton(
                      label: '项目主页',
                      icon: Icons.open_in_new,
                      onPressed: () => launchUrl(Uri.parse('https://github.com/MoYiC6/fanqie-desktop'), mode: LaunchMode.externalApplication),
                    ),
                    const SizedBox(width: 10),
                    const Spacer(),
                    AppButton(label: '关闭', kind: AppButtonKind.primary, onPressed: () => Navigator.of(context).pop()),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

Widget _section(String title, AppColors c, List<(String, String, String)> links) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: serifStyle(size: 13, weight: FontWeight.w600, color: c.textPrimary)),
      const SizedBox(height: 6),
      for (final l in links)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: GestureDetector(
            onTap: () => launchUrl(Uri.parse(l.$3), mode: LaunchMode.externalApplication),
            child: Row(
              children: [
                Text(l.$1, style: TextStyle(fontSize: 11.5, color: c.accent)),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(l.$2, style: TextStyle(fontSize: 11, color: c.textSecondary), maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ],
            ),
          ),
        ),
    ],
  );
}
