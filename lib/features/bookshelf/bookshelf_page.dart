/// 书架：本地书架 / 番茄阅读历史 / 离线书籍。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/navigation.dart';
import '../../data/models/library.dart';
import '../../data/repositories/bookshelf_repository.dart';
import '../../data/repositories/offline_repository.dart';
import '../../data/sources/fanqie/account_api.dart';
import '../../ui/theme/app_theme.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/widgets/common.dart';
import '../login/login_dialog.dart';

enum _Tab { shelf, history, offline }

class BookshelfPage extends StatefulWidget {
  const BookshelfPage({super.key});

  @override
  State<BookshelfPage> createState() => _BookshelfPageState();
}

class _BookshelfPageState extends State<BookshelfPage> with AutomaticKeepAliveClientMixin {
  _Tab _tab = _Tab.shelf;

  List<BookshelfItem> _history = const [];
  bool _historyLoading = false;
  String? _historyError;
  DateTime? _historyAt;

  /// 书架分组筛选：groupId（空串=全部，'__ungrouped__'=未分组）
  String _groupFilter = '';

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<BookshelfRepository>().load();
      context.read<OfflineRepository>().ensureLoaded();
    });
  }

  Future<void> _loadHistory({bool force = false}) async {
    if (!AccountApi.instance.loggedIn) {
      setState(() => _history = const []);
      return;
    }
    if (!force && _historyAt != null && DateTime.now().difference(_historyAt!) < const Duration(seconds: 60)) {
      return;
    }
    setState(() {
      _historyLoading = true;
      _historyError = null;
    });
    try {
      final list = await AccountApi.instance.getReadHistory();
      if (!mounted) return;
      setState(() {
        _history = list;
        _historyAt = DateTime.now();
        _historyLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _historyLoading = false;
        _historyError = '$e'.replaceFirst('HttpError: ', '');
      });
    }
  }

  String _whenText(String iso) {
    final t = DateTime.tryParse(iso)?.toLocal();
    if (t == null) return '';
    final now = DateTime.now();
    final hm = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    if (t.year == now.year && t.month == now.month && t.day == now.day) return '今天 $hm';
    final yesterday = now.subtract(const Duration(days: 1));
    if (t.year == yesterday.year && t.month == yesterday.month && t.day == yesterday.day) return '昨天 $hm';
    if (t.year == now.year) return '${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')} $hm';
    return '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final shelf = context.watch<BookshelfRepository>();
    final offline = context.watch<OfflineRepository>();

    final title = switch (_tab) {
      _Tab.shelf => '我的书架',
      _Tab.history => '阅读历史',
      _Tab.offline => '离线书籍',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageHeader(
          title: title,
          trailing: Row(
            children: [
              SegControl(
                options: const ['书架', '历史', '离线'],
                index: _tab.index,
                onChanged: (i) {
                  final tab = _Tab.values[i];
                  setState(() => _tab = tab);
                  if (tab == _Tab.history) _loadHistory();
                },
              ),
              const SizedBox(width: 10),
              if (_tab == _Tab.shelf)
                _SyncButton(
                  label: shelf.loggedIn ? (shelf.syncing ? '同步中' : '同步') : '登录同步',
                  spinning: shelf.syncing,
                  onTap: () async {
                    if (!shelf.loggedIn) {
                      await showLoginDialog(context);
                      await shelf.load();
                      return;
                    }
                    try {
                      await shelf.sync();
                    } catch (e) {
                      if (context.mounted) showToast(context, '书架同步失败：$e', error: true);
                    }
                  },
                ),
              if (_tab == _Tab.history && AccountApi.instance.loggedIn)
                _SyncButton(
                  label: _historyLoading ? '同步中' : '重新同步',
                  spinning: _historyLoading,
                  onTap: () => _loadHistory(force: true),
                ),
            ],
          ),
        ),
        Expanded(child: _buildBody(shelf, offline)),
      ],
    );
  }

  /// 书架里出现过的分组（按首次出现顺序）：(groupId, groupName, 数量)。
  /// 没分组的书单独归到 '__ungrouped__'。
  List<({String id, String name, int count})> _groupsOf(List<BookshelfItem> items) {
    final order = <String>[];
    final names = <String, String>{};
    final counts = <String, int>{};
    for (final item in items) {
      final id = item.groupId.isNotEmpty ? item.groupId : '__ungrouped__';
      if (!counts.containsKey(id)) {
        order.add(id);
        names[id] = item.groupId.isNotEmpty ? item.groupName : '未分组';
        counts[id] = 0;
      }
      counts[id] = counts[id]! + 1;
    }
    return [for (final id in order) (id: id, name: names[id] ?? '', count: counts[id] ?? 0)];
  }

  List<BookshelfItem> _visibleShelfItems(List<BookshelfItem> items) {
    if (_groupFilter.isEmpty) return items;
    final filtered = items.where((i) {
      final id = i.groupId.isNotEmpty ? i.groupId : '__ungrouped__';
      return id == _groupFilter;
    }).toList();
    // 选中的组已不存在（书被删光 / 换账号）时回退到全部
    if (filtered.isEmpty) return items;
    return filtered;
  }

  Widget _groupChips(List<({String id, String name, int count})> groups, int total) {
    final all = [('', '全部', total), ...groups.map((g) => (g.id, g.name, g.count))];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final g in all) ...[
            PillTab(
              label: g.$2,
              count: g.$3,
              active: _groupFilter == g.$1,
              onTap: () => setState(() => _groupFilter = g.$1),
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }

  Widget _buildBody(BookshelfRepository shelf, OfflineRepository offline) {
    switch (_tab) {
      case _Tab.shelf:
        if (shelf.loading && shelf.items.isEmpty) return const BookGridSkeleton(count: 12);
        if (shelf.items.isEmpty) {
          return EmptyState(
            title: '书架空空如也',
            description: '去发现或搜索页面添加喜欢的书籍，\n也可以在「下载」页导入本地 TXT / EPUB',
            action: AppButton(label: '去发现好书', kind: AppButtonKind.primary, onPressed: () => shellTab.value = ShellTabs.discover),
          );
        }
        final resume = _resumeItem(shelf.items);
        final groups = _groupsOf(shelf.items);
        final visible = _visibleShelfItems(shelf.items);
        return CustomScrollView(
          slivers: [
            if (resume != null)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 18),
                  child: _ContinueCard(
                    item: resume.$1,
                    offline: offline.of(resume.$1.book.id),
                    onTap: () => openReader(resume.$1.book.id, resume.$1.lastReadChapterId),
                    onDetail: () => openBook(resume.$1.book.id),
                  ),
                ),
              ),
            // 分组筛选：云书架下发 group_id/group_name 时才有分组可切
            if (groups.length > 1 || (groups.length == 1 && groups.first.id != '__ungrouped__'))
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: _groupChips(groups, shelf.items.length),
                ),
              ),
            SliverLayoutBuilder(builder: (context, constraints) {
              final columns = (constraints.crossAxisExtent / 150).floor().clamp(2, 12);
              return SliverGrid(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: 18,
                  mainAxisSpacing: 22,
                  childAspectRatio: 0.48,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, i) => _ShelfTile(
                    item: visible[i],
                    offline: offline.of(visible[i].book.id),
                    // 从书架点书直接进阅读页；没读过就传空，阅读页会从第一章开始
                    onTap: () => openReader(visible[i].book.id, visible[i].lastReadChapterId),
                    onRemove: () => shelf.remove(visible[i].book.id),
                  ),
                  childCount: visible.length,
                ),
              );
            }),
            const SliverToBoxAdapter(child: SizedBox(height: 28)),
          ],
        );

      case _Tab.history:
        if (!AccountApi.instance.loggedIn) {
          return EmptyState(
            title: '登录后可以看到最近在读的书',
            description: '这里的数据来自番茄账号的阅读历史，按阅读时间倒序，\n包括没加入书架、只点开过封面的书',
            action: AppButton(
              label: '登录番茄账号',
              kind: AppButtonKind.primary,
              onPressed: () async {
                await showLoginDialog(context);
                await _loadHistory(force: true);
              },
            ),
          );
        }
        if (_historyLoading && _history.isEmpty) return const BookGridSkeleton(count: 12);
        if (_historyError != null && _history.isEmpty) {
          return EmptyState(title: _historyError!);
        }
        if (_history.isEmpty) {
          return const EmptyState(title: '还没有阅读记录', description: '在番茄小说或本客户端里打开过的书都会出现在这里');
        }
        return Column(
          children: [
            if (_historyLoading)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: ClipRRect(borderRadius: BorderRadius.all(Radius.circular(2)), child: LinearProgressIndicator(minHeight: 3)),
              ),
            Expanded(
              child: LayoutBuilder(builder: (context, constraints) {
                final columns = (constraints.maxWidth / 150).floor().clamp(2, 12);
                return GridView.builder(
                  padding: const EdgeInsets.only(bottom: 28),
                  itemCount: _history.length,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    crossAxisSpacing: 18,
                    mainAxisSpacing: 22,
                    childAspectRatio: 0.46,
                  ),
                  itemBuilder: (context, i) {
                    final h = _history[i];
                    final shelfItem = shelf.itemOf(h.book.id);
                    final merged = h.lastReadChapterId.isEmpty && shelfItem != null
                        ? BookshelfItem(
                            book: h.book,
                            lastReadChapterId: shelfItem.lastReadChapterId,
                            lastReadChapterTitle: shelfItem.lastReadChapterTitle,
                            progress: shelfItem.progress,
                            addedAt: h.addedAt,
                            updatedAt: h.updatedAt,
                          )
                        : h;
                    return _HistoryTile(
                      item: merged,
                      when: _whenText(h.updatedAt),
                      // 历史里的书同样直接进阅读页，没进度从第一章开始
                      onTap: () => openReader(merged.book.id, merged.lastReadChapterId),
                    );
                  },
                );
              }),
            ),
          ],
        );

      case _Tab.offline:
        if (!offline.loaded) return const BookGridSkeleton(count: 8);
        if (offline.items.isEmpty) {
          return const EmptyState(
            title: '还没有离线书籍',
            description: '在书籍详情页点「下载离线」，整本正文会存到本地，断网也能读；\n也可以在这里导出 TXT / EPUB',
          );
        }
        return LayoutBuilder(builder: (context, constraints) {
          final columns = (constraints.maxWidth / 150).floor().clamp(2, 12);
          return GridView.builder(
            padding: const EdgeInsets.only(bottom: 28),
            itemCount: offline.items.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              crossAxisSpacing: 18,
              mainAxisSpacing: 22,
              childAspectRatio: 0.44,
            ),
            itemBuilder: (context, i) {
              final item = offline.items[i];
              return _OfflineTile(
                item: item,
                onTap: () => openReader(item.bookId, shelf.itemOf(item.bookId)?.lastReadChapterId ?? ''),
                onDelete: () => offline.delete(item.bookId),
              );
            },
          );
        });
    }
  }

  /// 接着读：最近更新且读过的那本
  (BookshelfItem, int)? _resumeItem(List<BookshelfItem> items) {
    BookshelfItem? best;
    for (final it in items) {
      if (it.lastReadChapterId.isEmpty) continue;
      if (best == null || it.updatedAt.compareTo(best.updatedAt) > 0) best = it;
    }
    if (best == null) return null;
    return (best, items.indexOf(best));
  }
}

class _SyncButton extends StatelessWidget {
  const _SyncButton({required this.label, required this.onTap, this.spinning = false});

  final String label;
  final VoidCallback onTap;
  final bool spinning;

  @override
  Widget build(BuildContext context) {
    return AppButton(
      label: label,
      dense: true,
      icon: spinning ? null : Icons.sync,
      busy: spinning,
      onPressed: spinning ? null : onTap,
      tooltip: label,
    );
  }
}

/// 书架顶部的「接着读」大卡
class _ContinueCard extends StatefulWidget {
  const _ContinueCard({required this.item, required this.onTap, required this.onDetail, this.offline});

  final BookshelfItem item;
  final VoidCallback onTap;
  final VoidCallback onDetail;
  final OfflineItem? offline;

  @override
  State<_ContinueCard> createState() => _ContinueCardState();
}

class _ContinueCardState extends State<_ContinueCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final item = widget.item;
    final percent = (item.progress * 100).round();
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: c.bgCard,
            borderRadius: BorderRadius.circular(Radiuses.lg),
            border: Border.all(color: _hover ? c.borderStrong : c.border),
            boxShadow: _hover ? c.shadowMd : c.shadowSm,
          ),
          child: Row(
            children: [
              SizedBox(
                width: 74,
                height: 106,
                child: DecoratedBox(
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(Radiuses.sm), boxShadow: c.coverShadow),
                  child: CoverSheen(child: BookCover(url: item.book.cover, title: item.book.title, author: item.book.author)),
                ),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Row(
                      children: [
                        Text('接着读', style: eyebrowStyle(c.accent)),
                        if (widget.offline?.state == OfflineState.done) ...[
                          const SizedBox(width: 8),
                          Tag('已离线'),
                        ],
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      item.book.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: serifStyle(size: 19, weight: FontWeight.w600, color: c.textPrimary),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item.lastReadChapterTitle.isEmpty ? '上次读到 ${item.lastReadChapterId}' : '读到 ${item.lastReadChapterTitle}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: uiStyle(size: 11.5, color: c.textTertiary),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(child: ProgressBar(value: item.progress)),
                        const SizedBox(width: 12),
                        Text('$percent%', style: monoStyle(size: 10.5, color: c.textTertiary)),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              AppButton(label: '继续阅读', kind: AppButtonKind.primary, onPressed: widget.onTap),
              const SizedBox(width: 8),
              AppButton(label: '详情', onPressed: widget.onDetail),
            ],
          ),
        ),
      ),
    );
  }
}

/// 书架格子：2:3 封面 + 一行书名 + 作者 + 读到哪
class _ShelfTile extends StatefulWidget {
  const _ShelfTile({required this.item, required this.onTap, required this.onRemove, this.offline});

  final BookshelfItem item;
  final VoidCallback onTap;
  final VoidCallback onRemove;
  final OfflineItem? offline;

  @override
  State<_ShelfTile> createState() => _ShelfTileState();
}

class _ShelfTileState extends State<_ShelfTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final item = widget.item;
    final off = widget.offline;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              transform: Matrix4.translationValues(0, _hover ? -3 : 0, 0),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(Radiuses.sm),
                boxShadow: _hover ? c.shadowMd : c.coverShadow,
              ),
              child: Stack(
                children: [
                  AspectRatio(
                    aspectRatio: 2 / 3,
                    child: CoverSheen(child: BookCover(url: item.book.cover, title: item.book.title, author: item.book.author)),
                  ),
                  if (off != null)
                    Positioned(
                      top: 6,
                      right: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: off.state == OfflineState.done ? c.accent : Colors.black.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          off.state == OfflineState.done ? '离线' : '${off.percent}%',
                          style: uiStyle(size: 9.5, weight: FontWeight.w600, color: Colors.white),
                        ),
                      ),
                    ),
                  if (_hover)
                    Positioned(
                      top: 6,
                      left: 6,
                      child: GestureDetector(
                        onTap: widget.onRemove,
                        child: Container(
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.5), shape: BoxShape.circle),
                          child: const Icon(Icons.close, size: 12, color: Colors.white),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 9),
            Text(item.book.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: uiStyle(size: 12.5, weight: FontWeight.w500, color: c.textPrimary)),
            const SizedBox(height: 3),
            Text(
              item.lastReadChapterTitle.isEmpty ? item.book.author : '读到 ${item.lastReadChapterTitle}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: uiStyle(size: 11, color: item.lastReadChapterTitle.isEmpty ? c.textTertiary : c.accent.withValues(alpha: 0.9)),
            ),
            const SizedBox(height: 5),
            ProgressBar(value: item.progress, height: 3),
          ],
        ),
      ),
    );
  }
}

class _HistoryTile extends StatelessWidget {
  const _HistoryTile({required this.item, required this.when, required this.onTap});

  final BookshelfItem item;
  final String when;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return GestureDetector(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 2 / 3,
            child: DecoratedBox(
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(Radiuses.sm), boxShadow: c.coverShadow),
              child: CoverSheen(child: BookCover(url: item.book.cover, title: item.book.title, author: item.book.author)),
            ),
          ),
          const SizedBox(height: 9),
          Text(item.book.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: uiStyle(size: 12.5, weight: FontWeight.w500, color: c.textPrimary)),
          const SizedBox(height: 3),
          Text(
            item.lastReadChapterId.isEmpty ? '刚看过书封' : item.lastReadChapterTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: uiStyle(size: 11, color: c.textTertiary),
          ),
          if (when.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(when, style: uiStyle(size: 10, color: c.textTertiary.withValues(alpha: 0.85))),
            ),
        ],
      ),
    );
  }
}

class _OfflineTile extends StatelessWidget {
  const _OfflineTile({required this.item, required this.onTap, required this.onDelete});

  final OfflineItem item;
  final VoidCallback onTap;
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
    return GestureDetector(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(Radiuses.sm), boxShadow: c.coverShadow),
            child: Stack(
              children: [
                AspectRatio(
                  aspectRatio: 2 / 3,
                  child: CoverSheen(child: BookCover(url: item.cover, title: item.title, author: '')),
                ),
                Positioned(
                  top: 6,
                  left: 6,
                  child: GestureDetector(
                    onTap: onDelete,
                    child: Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.45), shape: BoxShape.circle),
                      child: const Icon(Icons.close, size: 12, color: Colors.white),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 9),
          Text(item.title.isEmpty ? item.bookId : item.title,
              maxLines: 1, overflow: TextOverflow.ellipsis, style: uiStyle(size: 12.5, weight: FontWeight.w500, color: c.textPrimary)),
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(
              '$_stateText${item.failed > 0 && item.state != OfflineState.downloading ? ' · ${item.failed} 章未取到' : ''}',
              style: uiStyle(size: 11, color: c.textTertiary),
            ),
          ),
          const SizedBox(height: 6),
          ProgressBar(value: item.percent / 100, height: 3),
          const SizedBox(height: 4),
          Text('${item.done} / ${item.total} 章 · ${item.percent}%', style: monoStyle(size: 10, color: c.textTertiary)),
        ],
      ),
    );
  }
}
