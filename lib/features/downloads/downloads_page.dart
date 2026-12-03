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
    final offline = context.watch<OfflineRepository>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageHeader(
          title: '下载与导出',
          subtitle: '整本离线 · 导出 TXT / EPUB · 导入本地书与备份',
          trailing: SegControl(
            options: const ['离线下载', '本地与导出'],
            index: _tab,
            onChanged: (i) => setState(() => _tab = i),
          ),
        ),
        Expanded(child: _tab == 0 ? _buildOffline(offline) : _buildFiles()),
      ],
    );
  }

  Widget _buildOffline(OfflineRepository offline) {
    if (!offline.loaded) {
      return ListView.separated(
        itemCount: 4,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (_, __) => const Skeleton(width: double.infinity, height: 86, radius: Radiuses.md),
      );
    }
    if (offline.items.isEmpty) {
      return EmptyState(
        title: '还没有离线书籍',
        description: '在书籍详情页点「下载离线」，整本正文会存到本地，断网也能读。\n下载在后台进行，切换页面不会中断。',
        icon: Icons.download_outlined,
        action: AppButton(label: '去发现好书', kind: AppButtonKind.primary, onPressed: () => shellTab.value = 0),
      );
    }
    final total = offline.items.length;
    final done = offline.items.where((e) => e.state == OfflineState.done).length;
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Row(
              children: [
                Text('共 $total 本 · $done 本已完成', style: uiStyle(size: 11.5, color: context.colors.textTertiary)),
                const Spacer(),
                AppButton(
                  label: '打开数据目录',
                  dense: true,
                  icon: Icons.folder_open_outlined,
                  onPressed: () => openInExplorer(AppPaths.instance.root.path),
                ),
              ],
            ),
          ),
        ),
        SliverList.separated(
          itemCount: total,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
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
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 28)),
      ],
    );
  }

  Widget _buildFiles() {
    final c = context.colors;
    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        CardBox(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('本地书库', style: serifStyle(size: 15, weight: FontWeight.w600, color: c.textPrimary)),
              const SizedBox(height: 4),
              Text(
                '支持 TXT（按「第 x 章」自动分章）与 EPUB；导入后自动加入书架',
                style: uiStyle(size: 11, color: c.textTertiary, height: 1.7),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  AppButton(
                    label: '导入 TXT / EPUB',
                    kind: AppButtonKind.primary,
                    icon: Icons.file_open_outlined,
                    busy: _importing,
                    onPressed: _import,
                  ),
                  AppButton(label: '备份阅读数据', icon: Icons.archive_outlined, onPressed: _backup),
                  AppButton(label: '从备份恢复', icon: Icons.unarchive_outlined, onPressed: _restore),
                  AppButton(
                    label: '打开数据目录',
                    icon: Icons.folder_open_outlined,
                    onPressed: () => openInExplorer(AppPaths.instance.root.path),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              if (_locals.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text('还没有导入本地书。', style: uiStyle(size: 11.5, color: c.textTertiary)),
                )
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
            ],
          ),
        ),
        const SizedBox(height: 18),
        CardBox(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text('导出与备份文件', style: serifStyle(size: 15, weight: FontWeight.w600, color: c.textPrimary)),
                  const Spacer(),
                  if (_loadedFiles && _exports.isNotEmpty)
                    Text('${_exports.length} 个文件', style: uiStyle(size: 11, color: c.textTertiary)),
                ],
              ),
              const SizedBox(height: 4),
              Text('导出的 TXT / EPUB 与本地备份都放在数据目录的 exports 下', style: uiStyle(size: 11, color: c.textTertiary)),
              const SizedBox(height: 8),
              if (!_loadedFiles)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Skeleton(width: double.infinity, height: 44, radius: Radiuses.sm),
                )
              else if (_exports.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text('还没有导出文件。在书籍详情页可以导出 TXT / EPUB。', style: uiStyle(size: 11.5, color: c.textTertiary)),
                )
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
          ),
        ),
      ],
    );
  }
}

class _OfflineRow extends StatefulWidget {
  const _OfflineRow({required this.item, required this.onOpen, required this.onToggle, required this.onDelete});

  final OfflineItem item;
  final VoidCallback onOpen;
  final VoidCallback onToggle;
  final VoidCallback onDelete;

  @override
  State<_OfflineRow> createState() => _OfflineRowState();
}

class _OfflineRowState extends State<_OfflineRow> {
  bool _hover = false;

  String get _stateText => switch (widget.item.state) {
        OfflineState.downloading => '下载中',
        OfflineState.paused => '已暂停',
        OfflineState.done => '已下载',
        OfflineState.error => '出错',
      };

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final item = widget.item;
    final running = item.state == OfflineState.downloading;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onOpen,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: c.bgCard,
            borderRadius: BorderRadius.circular(Radiuses.md),
            border: Border.all(color: _hover ? c.borderStrong : c.border),
            boxShadow: _hover ? c.shadowMd : c.shadowSm,
          ),
          child: Row(
            children: [
              SizedBox(
                width: 48,
                height: 64,
                child: CoverSheen(child: BookCover(url: item.cover, title: item.title, showTitle: false)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            item.title.isEmpty ? item.bookId : item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: uiStyle(size: 13, weight: FontWeight.w500, color: c.textPrimary),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: item.state == OfflineState.done ? c.accentSoft : c.bgCardAlt,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            _stateText,
                            style: uiStyle(
                              size: 9.5,
                              weight: FontWeight.w600,
                              color: item.state == OfflineState.error
                                  ? c.danger
                                  : (item.state == OfflineState.done ? c.accent : c.textSecondary),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '${item.done}/${item.total} 章${item.failed > 0 && !running ? ' · ${item.failed} 章未取到' : ''}',
                      style: uiStyle(size: 11, color: item.state == OfflineState.error ? c.danger : c.textTertiary),
                    ),
                    const SizedBox(height: 7),
                    Row(
                      children: [
                        Expanded(child: ProgressBar(value: item.percent / 100, height: 3)),
                        const SizedBox(width: 10),
                        Text('${item.percent}%', style: monoStyle(size: 10, color: c.textTertiary)),
                      ],
                    ),
                    if (item.error.isNotEmpty && item.state == OfflineState.error)
                      Padding(
                        padding: const EdgeInsets.only(top: 5),
                        child: Text(item.error, maxLines: 1, overflow: TextOverflow.ellipsis, style: uiStyle(size: 10.5, color: c.danger)),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              IconAction(
                icon: running ? Icons.pause_circle_outline : Icons.play_circle_outline,
                tooltip: running ? '暂停' : '继续下载',
                onPressed: widget.onToggle,
              ),
              IconAction(icon: Icons.delete_outline, tooltip: '删除离线文件', onPressed: widget.onDelete),
            ],
          ),
        ),
      ),
    );
  }
}

class _FileRow extends StatefulWidget {
  const _FileRow({required this.icon, required this.title, required this.subtitle, required this.onTap, this.trailing});

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  State<_FileRow> createState() => _FileRowState();
}

class _FileRowState extends State<_FileRow> {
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
          duration: const Duration(milliseconds: 120),
          margin: const EdgeInsets.only(top: 6),
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 10),
          decoration: BoxDecoration(
            color: _hover ? c.bgCardAlt : Colors.transparent,
            borderRadius: BorderRadius.circular(Radiuses.sm),
          ),
          child: Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(color: c.bgCardAlt, borderRadius: BorderRadius.circular(Radiuses.sm)),
                child: Icon(widget.icon, size: 15, color: c.textSecondary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: uiStyle(size: 12.5, color: c.textPrimary)),
                    const SizedBox(height: 2),
                    Text(widget.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: uiStyle(size: 10.5, color: c.textTertiary)),
                  ],
                ),
              ),
              if (widget.trailing != null) widget.trailing!,
            ],
          ),
        ),
      ),
    );
  }
}
