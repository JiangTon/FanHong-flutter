/// 设置里的「数据目录」区块：查看、更改（带迁移）、恢复默认。
library;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../../core/platform.dart';
import '../../core/storage/paths.dart';
import '../../core/storage/relocation.dart';
import '../../data/services/audio_cache.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/widgets/common.dart';

class StorageSection extends StatefulWidget {
  const StorageSection({super.key});

  @override
  State<StorageSection> createState() => _StorageSectionState();
}

class _StorageSectionState extends State<StorageSection> {
  bool _busy = false;
  /// 听书音频缓存占用（每章解密后约 7 MB，会一直累积）
  int _audioBytes = 0;

  @override
  void initState() {
    super.initState();
    _loadAudioSize();
  }

  Future<void> _loadAudioSize() async {
    final size = await AudioClipCache.instance.size();
    if (mounted) setState(() => _audioBytes = size);
  }

  Future<void> _clearAudio() async {
    await AudioClipCache.instance.clear();
    await _loadAudioSize();
    if (mounted) showToast(context, '已清理听书缓存');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final paths = AppPaths.instance;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: SelectableText(
                paths.root.path,
                style: TextStyle(fontSize: 11, color: c.textSecondary, height: 1.6),
              ),
            ),
            if (paths.isCustom)
              Container(
                margin: const EdgeInsets.only(left: 8),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: c.accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text('自定义', style: TextStyle(fontSize: 10, color: c.accent)),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          paths.isCustom
              ? '数据不在系统默认位置。更改目录会把 data / cache / offline / exports / imports 整份复制过去，原目录保留不动。'
              : '当前在系统默认位置。可以把数据挪到空间更大的盘，已下载的书、书架和设置都会一起搬过去。',
          style: TextStyle(fontSize: 11, color: c.textSecondary, height: 1.7),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            AppButton(
              label: '更改数据目录',
              icon: Icons.drive_file_move_outline,
              dense: true,
              busy: _busy,
              onPressed: _change,
            ),
            AppButton(
              label: '打开数据目录',
              dense: true,
              onPressed: () => openInExplorer(paths.root.path),
            ),
            AppButton(
              label: '打开导出目录',
              dense: true,
              onPressed: () => openInExplorer(paths.exportsDir.path),
            ),
            if (paths.isCustom)
              AppButton(
                label: '恢复默认目录',
                dense: true,
                kind: AppButtonKind.ghost,
                onPressed: _resetToDefault,
              ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: Text(
                '听书缓存：${formatBytes(_audioBytes)}'
                '（每章解密后约 7 MB，重听同一章不会重复下载）',
                style: TextStyle(fontSize: 11, color: c.textSecondary, height: 1.6),
              ),
            ),
            AppButton(
              label: '清理',
              dense: true,
              kind: AppButtonKind.ghost,
              onPressed: _audioBytes == 0 ? null : _clearAudio,
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _change() async {
    final picked = await getDirectoryPath(
      initialDirectory: AppPaths.instance.root.path,
      confirmButtonText: '放到这里',
    );
    if (picked == null || picked.isEmpty || !mounted) return;

    setState(() => _busy = true);
    DataSize size;
    bool merged;
    try {
      await DataRelocation.validate(picked);
      size = await DataRelocation.measure();
      merged = await DataRelocation.hasExistingData(picked);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        showToast(context, '$e'.replaceFirst('RelocationException: ', ''), error: true);
      }
      return;
    }
    if (!mounted) return;
    setState(() => _busy = false);

    final ok = await _confirm(picked, size, merged);
    if (ok != true || !mounted) return;

    final result = await _migrate(picked);
    if (result == null || !mounted) return;
    await _done(result);
  }

  Future<bool?> _confirm(String target, DataSize size, bool merged) {
    final c = context.colors;
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: c.bgPrimary,
        title: Text('迁移到新目录？', style: TextStyle(fontSize: 15, color: c.textPrimary)),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _row('新目录', target, c),
              const SizedBox(height: 6),
              _row('要复制的数据', '${size.files} 个文件 · ${size.readable}', c),
              const SizedBox(height: 12),
              Text(
                size.isEmpty
                    ? '当前还没有数据，只是把空目录挪过去。'
                    : '原目录不会被删除，数据会先整份复制过去并核对文件数，确认无误才切换。',
                style: TextStyle(fontSize: 11.5, height: 1.7, color: c.textSecondary),
              ),
              if (merged) ...[
                const SizedBox(height: 8),
                Text(
                  '这个目录里已经有数据，同名文件会被覆盖。',
                  style: TextStyle(fontSize: 11.5, height: 1.7, color: c.accent),
                ),
              ],
              const SizedBox(height: 10),
              Text(
                '迁移完成后需要重启应用才生效。',
                style: TextStyle(fontSize: 11.5, color: c.textSecondary),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('开始迁移'),
          ),
        ],
      ),
    );
  }

  Future<RelocationResult?> _migrate(String target) async {
    final c = context.colors;
    final progress = ValueNotifier<({int done, int total})>((done: 0, total: 0));
    if (!mounted) return null;

    // 进度框：迁移过程不能取消（文件复制到一半取消反而更乱），
    // 但明确告诉用户在复制什么
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => PopScope(
        canPop: false,
        child: AlertDialog(
          backgroundColor: c.bgPrimary,
          title: Text('正在迁移数据', style: TextStyle(fontSize: 15, color: c.textPrimary)),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(target, style: TextStyle(fontSize: 11, color: c.textSecondary)),
                const SizedBox(height: 14),
                ValueListenableBuilder<({int done, int total})>(
                  valueListenable: progress,
                  builder: (context, value, _) {
                    final ratio = value.total == 0 ? null : value.done / value.total;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        LinearProgressIndicator(
                          value: ratio,
                          minHeight: 4,
                          backgroundColor: c.border,
                          color: c.accent,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          value.total == 0 ? '正在统计…' : '${value.done} / ${value.total} 个文件',
                          style: TextStyle(fontSize: 11, color: c.textSecondary),
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );

    try {
      final result = await DataRelocation.relocate(
        target,
        onProgress: (done, total) => progress.value = (done: done, total: total),
      );
      if (mounted) Navigator.of(context, rootNavigator: true).pop();
      return result;
    } catch (e) {
      if (mounted) Navigator.of(context, rootNavigator: true).pop();
      if (mounted) {
        showToast(context, '$e'.replaceFirst('RelocationException: ', ''), error: true);
      }
      return null;
    } finally {
      progress.dispose();
    }
  }

  Future<void> _done(RelocationResult result) async {
    final c = context.colors;
    final restart = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: c.bgPrimary,
        title: Text('迁移完成', style: TextStyle(fontSize: 15, color: c.textPrimary)),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _row('新位置', result.target, c),
              const SizedBox(height: 6),
              _row('已复制', '${result.copied} 个文件'
                  '${result.skipped > 0 ? '，跳过 ${result.skipped} 个已存在的' : ''}', c),
              const SizedBox(height: 6),
              _row('原位置', result.previous, c),
              const SizedBox(height: 12),
              Text(
                '原目录的数据还在，确认新目录一切正常后可以自己删掉。重启应用后生效。',
                style: TextStyle(fontSize: 11.5, height: 1.7, color: c.textSecondary),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('稍后手动重启'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('立即重启'),
          ),
        ],
      ),
    );
    if (restart == true) await relaunchApp();
  }

  Future<void> _resetToDefault() async {
    final c = context.colors;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: c.bgPrimary,
        title: Text('恢复默认目录？', style: TextStyle(fontSize: 15, color: c.textPrimary)),
        content: SizedBox(
          width: 420,
          child: Text(
            '只是不再指向自定义目录，数据本身不会被删除也不会被搬回来。\n'
            '默认目录：${AppPaths.defaultRoot.path}\n\n'
            '如果默认目录里还是旧数据，重启后看到的就是那份旧的。',
            style: TextStyle(fontSize: 11.5, height: 1.7, color: c.textSecondary),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('取消')),
          TextButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('恢复默认')),
        ],
      ),
    );
    if (ok != true) return;
    await DataRelocation.resetToDefault();
    if (mounted) {
      final restart = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: c.bgPrimary,
          title: Text('已恢复默认目录', style: TextStyle(fontSize: 15, color: c.textPrimary)),
          content: Text('重启后生效。', style: TextStyle(fontSize: 12, color: c.textSecondary)),
          actions: [
            TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('稍后')),
            TextButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('立即重启')),
          ],
        ),
      );
      if (restart == true) await relaunchApp();
    }
  }

  Widget _row(String label, String value, AppColors c) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 72,
            child: Text(label, style: TextStyle(fontSize: 11, color: c.textSecondary)),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: TextStyle(fontSize: 11, color: c.textPrimary, height: 1.5),
            ),
          ),
        ],
      );
}
