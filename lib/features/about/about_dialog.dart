/// 开源与关于。
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_info.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/widgets/common.dart';

/// 本项目地址：关于弹窗里的「项目主页」都指向这里
const String projectUrl = 'https://github.com/JiangTon/Fanqie-story-flutter';

/// 构建时间取 `data/app.so` 的修改时间——Dart 代码编译进这个文件，
/// 它比 exe 的时间戳可靠（exe 只在 runner 改动时才会重新链接）。
/// 这样打开关于弹窗就能确认「我跑的是不是最新构建」。
String buildStamp() {
  try {
    final exe = File(Platform.resolvedExecutable);
    final so = File('${exe.parent.path}${Platform.pathSeparator}data${Platform.pathSeparator}app.so');
    final file = so.existsSync() ? so : exe;
    final t = file.statSync().modified;
    String two(int v) => v.toString().padLeft(2, '0');
    final os = switch (Platform.operatingSystem) {
      'windows' => 'Windows',
      'macos' => 'macOS',
      'linux' => 'Linux',
      final other => other,
    };
    return '${t.year}-${two(t.month)}-${two(t.day)} ${two(t.hour)}:${two(t.minute)} · $os';
  } catch (_) {
    return '';
  }
}

Future<void> showAboutDialogBox(BuildContext context) async {
  await showDialog<void>(
    context: context,
    builder: (context) {
      final c = context.colors;
      return Dialog(
        backgroundColor: c.bgCard,
        insetPadding: const EdgeInsets.all(40),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: c.border),
        ),
        child: SizedBox(
          width: 520,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(26, 24, 26, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: c.bgCardAlt,
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(color: c.border),
                      ),
                      child: Image.asset(
                        'assets/icon/logo_256.png',
                        fit: BoxFit.contain,
                        filterQuality: FilterQuality.medium,
                        errorBuilder: (_, __, ___) => Icon(Icons.auto_stories, size: 20, color: c.accent),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(appName, style: serifStyle(size: 19, weight: FontWeight.w600, color: c.textPrimary, letterSpacing: 0.4)),
                          const SizedBox(height: 4),
                          Text('阅读、离线与导出 · 跨平台桌面客户端', style: uiStyle(size: 11.5, color: c.textTertiary)),
                          if (buildStamp().isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text('构建于 ${buildStamp()}', style: monoStyle(size: 10, color: c.textTertiary)),
                          ],
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: c.bgCardAlt, borderRadius: BorderRadius.circular(20), border: Border.all(color: c.border)),
                      child: Text(appVersionLabel, style: monoStyle(size: 10.5, color: c.textSecondary)),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Text(
                  '把桌面端的阅读体验与下载器的导出能力合成一个客户端：发现、搜索、书架、连续阅读、离线整本、'
                  'TXT / EPUB 导出、本地书导入与备份。同一套 Flutter 代码可跑 Windows / macOS / Linux。',
                  style: uiStyle(size: 12, height: 1.85, color: c.textSecondary),
                ),
                const SizedBox(height: 18),
                Text('相关链接', style: eyebrowStyle(c.textTertiary)),
                const SizedBox(height: 8),
                _LinkRow(
                  icon: Icons.code,
                  title: '本项目源码',
                  subtitle: 'github.com/JiangTon/Fanqie-story-flutter',
                  url: projectUrl,
                  accent: true,
                ),
                const SizedBox(height: 6),
                _LinkRow(
                  icon: Icons.extension_outlined,
                  title: 'fanqie-desktop',
                  subtitle: '界面与交互蓝本；App / 网页接口与签名由它的 Rust 实现移植',
                  url: 'https://github.com/MoYiC6/fanqie-desktop',
                ),
                const SizedBox(height: 6),
                _LinkRow(
                  icon: Icons.download_outlined,
                  title: 'Fanqie-novel-Downloader',
                  subtitle: '整本离线、导出与本地书导入的设计参考',
                  url: 'https://github.com/POf-L/Fanqie-novel-Downloader',
                ),
                const SizedBox(height: 18),
                Container(height: 1, color: c.border),
                const SizedBox(height: 14),
                Text('免责声明', style: serifStyle(size: 13, weight: FontWeight.w600, color: c.textPrimary)),
                const SizedBox(height: 6),
                Text(
                  '本项目为非官方第三方客户端，与番茄小说及北京字节跳动科技有限公司无任何关联。'
                  '不存储、不分发任何小说内容，所有数据均由使用者设备直接向官方服务器请求。仅供个人学习与技术研究，请支持正版。',
                  style: uiStyle(size: 11, height: 1.8, color: c.textTertiary),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    AppButton(
                      label: '项目主页',
                      kind: AppButtonKind.primary,
                      icon: Icons.open_in_new,
                      onPressed: () => launchUrl(Uri.parse(projectUrl), mode: LaunchMode.externalApplication),
                    ),
                    const Spacer(),
                    AppButton(label: '关闭', onPressed: () => Navigator.of(context).pop()),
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

/// 一行链接：图标 + 名称 + 说明，整行可点
class _LinkRow extends StatefulWidget {
  const _LinkRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.url,
    this.accent = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String url;
  final bool accent;

  @override
  State<_LinkRow> createState() => _LinkRowState();
}

class _LinkRowState extends State<_LinkRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: () => launchUrl(Uri.parse(widget.url), mode: LaunchMode.externalApplication),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 130),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            color: _hover ? c.bgCardAlt : (widget.accent ? c.accentSoft : Colors.transparent),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: widget.accent ? Colors.transparent : c.border.withValues(alpha: _hover ? 1 : 0.6)),
          ),
          child: Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: widget.accent ? c.accentSoftStrong : c.bgCardAlt,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(widget.icon, size: 15, color: widget.accent ? c.accent : c.textSecondary),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: uiStyle(
                        size: 12.5,
                        weight: FontWeight.w500,
                        color: widget.accent ? c.accent : c.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(widget.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: uiStyle(size: 10.5, color: c.textTertiary)),
                  ],
                ),
              ),
              Icon(Icons.north_east, size: 13, color: _hover ? c.accent : c.textTertiary),
            ],
          ),
        ),
      ),
    );
  }
}
