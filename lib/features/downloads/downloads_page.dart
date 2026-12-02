/// 下载与导出中心：离线下载管理、本地 TXT / EPUB 导入、导出记录与备份。
library;

import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/navigation.dart';
import '../../core/platform.dart';
import '../../core/storage/paths.dart';
import '../../data/models/library.dart';
import '../../data/repositories/bookshelf_repository.dart';
import '../../data/repositories/local_library.dart';
import '../../data/repositories/offline_repository.dart';
import '../../data/services/backup_service.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/widgets/common.dart';

class DownloadsPage extends StatefulWidget {
  const DownloadsPage({super.key});

  @override
  State<DownloadsPage> createState() => _DownloadsPageState();
}

class _DownloadsPageState extends State<DownloadsPage> with AutomaticKeepAliveClientMixin {
  int _tab = 0;
  bool _importing = false;
  List<LocalBook> _locals = const [];
  List<FileSystemEntity> _exports = const [];
  bool _loadedFiles = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      context.read<OfflineRepository>().ensureLoaded();
      _locals = LocalLibrary.instance.all();
      await _refreshExports();
    });
  }

  Future<void> _refreshExports() async {
    final dir = AppPaths.instance.exportsDir;
    final list = dir.existsSync()
        ? (dir.listSync()..sort((a, b) => b.statSync().modified.compareTo(a.statSync().modified)))
        : <FileSystemEntity>[];
    if (mounted) {
      setState(() {
        _exports = list;
        _loadedFiles = true;
      });
    }
  }

  Future<void> _import() async {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(label: '电子书', extensions: ['txt', 'epub']),
      ],
    );
    if (file == null) return;
    setState(() => _importing = true);
    try {
      final book = await LocalLibrary.instance.importFile(File(file.path));
      await context.read<BookshelfRepository>().add(book.book);
      if (mounted) {
        setState(() => _locals = LocalLibrary.instance.all());
        showToast(context, '已导入《${book.book.title}》，共 ${book.chapters.length} 章');
      }
    } catch (e) {
      if (mounted) showToast(context, '导入失败：$e', error: true);
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<void> _backup() async {
    try {
      final file = await BackupService.createLocalBackup();
      if (mounted) {
        showToast(context, '已备份到 ${file.path}');
        await _refreshExports();
      }
    } catch (e) {
      if (mounted) showToast(context, '备份失败：$e', error: true);
    }
  }

  Future<void> _restore() async {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(label: '备份', extensions: ['zip']),
      ],
    );
    if (file == null) return;
    try {
      final n = await BackupService.restoreLocalBackup(File(file.path));
      if (mounted) {
        showToast(context, '已恢复 $n 个数据文件');
        setState(() => _locals = LocalLibrary.instance.all());
      }
    } catch (e) {
      if (mounted) showToast(context, '恢复失败：$e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final c = context.colors;
    final offline = context.watch<OfflineRepository>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('下载与导出', style: serifStyle(size: 27, weight: FontWeight.w600, color: c.textPrimary)),
        const SizedBox(height: 6),
        Text('整本离线、导出 TXT / EPUB、导入本地书与备份', style: TextStyle(fontSize: 12.5, color: c.textSecondary)),
        const SizedBox(height: 16),
        Row(
          children: [
            PillTab(label: '离线下载', active: _tab == 0, count: offline.items.length, onTap: () => setState(() => _tab = 0)),
            const SizedBox(width: 8),
            PillTab(label: '本地与导出', active: _tab == 1, onTap: () => setState(() => _tab = 1)),
          ],
        ),
        const SizedBox(height: 18),
        Expanded(child: _tab == 0 ? _buildOffline(offline) : _buildFiles()),
      ],
    );
  }

  Widget _buildOffline(OfflineRepository offline) {
    final c = context.colors;
    if (!offline.loaded) {
      return ListView.separated(
        itemCount: 4,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (_, __) => const Skeleton(width: double.infinity, height: 74, radius: 10),
      );
    }
    if (offline.items.isEmpty) {
      return const EmptyState(
        title: '还没有离线书籍',
        description: '在书籍详情页点「下载离线」，整本正文会存到本地，断网也能读。\n下载在后台进行，切换页面不会中断。',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 28),
      itemCount: offline.items.length,
      separatorBuilder: (_, __) => Divider(height: 1, color: c.border),
      itemBuilder: (context, i) {
        final item = offline.items[i];
        return _OfflineRow(
          item: item,
          onOpen: () => openBook(item.bookId),
          onToggle: () async {
            if (item.state == OfflineState.downloading) {
              await offline.pause(item.bookId);
            } else {
              await offline.start(item.bookId);
            }
          },
          onDelete: () => offline.delete(item.bookId),
        );
      },
    );
  }

  Widget _buildFiles() {
    final c = context.colors;
    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        _section('本地书库', c),
        const SizedBox(height: 8),
        Row(
          children: [
            AppButton(label: '导入 TXT / EPUB', kind: AppButtonKind.primary, icon: Icons.file_open_outlined, busy: _importing, onPressed: _import),
            const SizedBox(width: 10),
            AppButton(label: '备份阅读数据', icon: Icons.archive_outlined, onPressed: _backup),
            const SizedBox(width: 10),
            AppButton(label: '从备份恢复', icon: Icons.unarchive_outlined, onPressed: _restore),
            const SizedBox(width: 10),
            AppButton(
              label: '打开数据目录',
              icon: Icons.folder_open_outlined,
              onPressed: () => openInExplorer(AppPaths.instance.root.path),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (_locals.isEmpty)
          Text('还没有导入本地书。支持 TXT（按「第 x 章」自动分章）与 EPUB。',
              style: TextStyle(fontSize: 12, color: c.textSecondary))
        else
          for (final book in _locals)
            _FileRow(
              icon: Icons.menu_book_outlined,
              title: book.book.title,
              subtitle: '${book.book.author} · ${book.chapters.length} 章 · 本地导入',
              onTap: () => openBook(book.book.id),
              trailing: IconAction(
                icon: Icons.delete_outline,
                tooltip: '删除本地书',
                onPressed: () async {
                  await LocalLibrary.instance.delete(book.book.id);
                  await context.read<BookshelfRepository>().remove(book.book.id);
                  if (mounted) setState(() => _locals = LocalLibrary.instance.all());
                },
              ),
            ),
        const SizedBox(height: 26),
        _section('导出与备份文件', c),
        const SizedBox(height: 8),
        if (!_loadedFiles)
          const Skeleton(width: double.infinity, height: 50, radius: 8)
        else if (_exports.isEmpty)
          Text('还没有导出文件。在书籍详情页可以导出 TXT / EPUB。', style: TextStyle(fontSize: 12, color: c.textSecondary))
        else
          for (final f in _exports)
            _FileRow(
              icon: f.path.endsWith('.epub')
                  ? Icons.auto_stories_outlined
                  : (f.path.endsWith('.zip') ? Icons.archive_outlined : Icons.description_outlined),
              title: f.path.split(Platform.pathSeparator).last,
              subtitle: '${formatBytes(f.statSync().size)} · ${formatTime(f.statSync().modified)}',
              onTap: () => openInExplorer(f.path),
              trailing: IconAction(
                icon: Icons.delete_outline,
                tooltip: '删除文件',
                onPressed: () async {
                  try {
                    f.deleteSync();
                  } catch (_) {}
                  await _refreshExports();
                },
              ),
            ),
      ],
    );
  }

  Widget _section(String title, AppColors c) => Text(title, style: TextStyle(fontSize: 13.5, color: c.textPrimary, fontWeight: FontWeight.w600));
}

class _OfflineRow extends StatelessWidget {
  const _OfflineRow({required this.item, required this.onOpen, required this.onToggle, required this.onDelete});

  final OfflineItem item;
  final VoidCallback onOpen;
  final VoidCallback onToggle;
  final VoidCallback onDelete;

  String get _stateText => switch (item.state) {
        OfflineState.downloading => '下载中',
        OfflineState.paused => '已暂停',
        OfflineState.done => '已下载',
        OfflineState.error => '出错',
      };

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final running = item.state == OfflineState.downloading;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          GestureDetector(
            onTap: onOpen,
            child: SizedBox(width: 48, height: 64, child: BookCover(url: item.cover, title: item.title, radius: 6)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GestureDetector(
                  onTap: onOpen,
                  child: Text(item.title.isEmpty ? item.bookId : item.title,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: serifStyle(size: 13.5, color: c.textPrimary)),
                ),
                const SizedBox(height: 3),
                Text(
                  '$_stateText${item.failed > 0 && !running ? ' · ${item.failed} 章未取到' : ''} · ${item.done}/${item.total} 章',
                  style: TextStyle(fontSize: 11.5, color: item.state == OfflineState.error ? c.danger : c.textSecondary),
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    value: item.percent / 100,
                    minHeight: 3,
                    backgroundColor: c.bgCard,
                    valueColor: AlwaysStoppedAnimation(c.accent),
                  ),
                ),
                if (item.error.isNotEmpty && item.state == OfflineState.error)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(item.error, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10.5, color: c.danger)),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text('${item.percent}%', style: TextStyle(fontSize: 11.5, color: c.textSecondary)),
          const SizedBox(width: 10),
          IconAction(
            icon: running ? Icons.pause_circle_outline : Icons.play_circle_outline,
            tooltip: running ? '暂停' : '继续下载',
            onPressed: onToggle,
          ),
          IconAction(icon: Icons.delete_outline, tooltip: '删除离线文件', onPressed: onDelete),
        ],
      ),
    );
  }
}

class _FileRow extends StatelessWidget {
  const _FileRow({required this.icon, required this.title, required this.subtitle, required this.onTap, this.trailing});

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.border.withValues(alpha: 0.7)))),
        child: Row(
          children: [
            Icon(icon, size: 17, color: c.textSecondary),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: c.textPrimary)),
                  const SizedBox(height: 2),
                  Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: c.textSecondary)),
                ],
              ),
            ),
            if (trailing != null) trailing!,
          ],
        ),
      ),
    );
  }
}
