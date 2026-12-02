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
    final c = context.colors;

    final title = switch (_tab) {
      _Tab.shelf => '我的书架',
      _Tab.history => '阅读历史',
      _Tab.offline => '离线书籍',
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(title, style: serifStyle(size: 27, weight: FontWeight.w600, color: c.textPrimary)),
            const SizedBox(width: 14),
            if (_tab == _Tab.offline)
              Expanded(
                child: Text(
                  offline.items.isEmpty
                      ? '还没有下载的书'
                      : '${offline.items.where((e) => e.state == OfflineState.done).length} 本已下载完成，共 ${offline.items.length} 本',
                  style: TextStyle(fontSize: 12.5, color: c.textSecondary),
                ),
              )
            else
              const Spacer(),
            if (_tab == _Tab.shelf)
              _SyncButton(
                label: shelf.loggedIn ? (shelf.syncing ? '同步中…' : '已与番茄账号同步') : '登录后与番茄小说 App 同步书架',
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
                label: _historyLoading ? '同步中…' : '重新同步',
                spinning: _historyLoading,
                onTap: () => _loadHistory(force: true),
              ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            PillTab(label: '书架', active: _tab == _Tab.shelf, count: shelf.items.length, onTap: () => setState(() => _tab = _Tab.shelf)),
            const SizedBox(width: 8),
            PillTab(
              label: '历史',
              active: _tab == _Tab.history,
              count: _history.length,
              onTap: () {
                setState(() => _tab = _Tab.history);
                _loadHistory();
              },
            ),
            const SizedBox(width: 8),
            PillTab(label: '离线', active: _tab == _Tab.offline, count: offline.items.length, onTap: () => setState(() => _tab = _Tab.offline)),
          ],
        ),
        const SizedBox(height: 18),
        Expanded(child: _buildBody(shelf, offline)),
      ],
    );
  }

  Widget _buildBody(BookshelfRepository shelf, OfflineRepository offline) {
    switch (_tab) {
      case _Tab.shelf:
        if (shelf.loading && shelf.items.isEmpty) return const BookGridSkeleton(count: 12);
        if (shelf.items.isEmpty) {
          return const EmptyState(title: '书架空空如也', description: '去发现或搜索页面添加喜欢的书籍，\n也可以在「下载」页导入本地 TXT / EPUB');
        }
        return LayoutBuilder(builder: (context, constraints) {
          final columns = (constraints.maxWidth / 160).floor().clamp(2, 12);
          return GridView.builder(
            padding: const EdgeInsets.only(bottom: 28),
            itemCount: shelf.items.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              crossAxisSpacing: 20,
              mainAxisSpacing: 24,
              childAspectRatio: 0.47,
            ),
            itemBuilder: (context, i) {
              final item = shelf.items[i];
              final off = offline.of(item.book.id);
              return _ShelfCard(
                item: item,
                offline: off,
                onTap: () {
                  if (item.lastReadChapterId.isNotEmpty) {
                    openReader(item.book.id, item.lastReadChapterId);
                  } else {
                    openBook(item.book.id);
                  }
                },
                onRemove: () => shelf.remove(item.book.id),
              );
            },
          );
        });

      case _Tab.history:
        if (!AccountApi.instance.loggedIn) {
          return EmptyState(
            title: '登录后可以看到最近在读的书',
            description: '这里的数据来自番茄账号的阅读历史，按阅读时间倒序，\n包括没加入书架、只点开过封面的书',
            action: AppButton(label: '登录番茄账号', kind: AppButtonKind.primary, onPressed: () async {
              await showLoginDialog(context);
              await _loadHistory(force: true);
            }),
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
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: const LinearProgressIndicator(minHeight: 3),
                ),
              ),
            Expanded(
              child: LayoutBuilder(builder: (context, constraints) {
                final columns = (constraints.maxWidth / 160).floor().clamp(2, 12);
                return GridView.builder(
                  padding: const EdgeInsets.only(bottom: 28),
                  itemCount: _history.length,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    crossAxisSpacing: 20,
                    mainAxisSpacing: 24,
                    childAspectRatio: 0.44,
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
                    return _HistoryCard(
                      item: merged,
                      when: _whenText(h.updatedAt),
                      onTap: () {
                        if (merged.lastReadChapterId.isNotEmpty) {
                          openReader(merged.book.id, merged.lastReadChapterId);
                        } else {
                          openBook(merged.book.id);
                        }
                      },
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
          final columns = (constraints.maxWidth / 160).floor().clamp(2, 12);
          return GridView.builder(
            padding: const EdgeInsets.only(bottom: 28),
            itemCount: offline.items.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              crossAxisSpacing: 20,
              mainAxisSpacing: 24,
              childAspectRatio: 0.47,
            ),
            itemBuilder: (context, i) {
              final item = offline.items[i];
              return _OfflineCard(
                item: item,
                onTap: () => openBook(item.bookId),
                onDelete: () => offline.delete(item.bookId),
              );
            },
          );
        });
    }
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

class _ShelfCard extends StatefulWidget {
  const _ShelfCard({required this.item, required this.offline, required this.onTap, required this.onRemove});

  final BookshelfItem item;
  final OfflineItem? offline;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  State<_ShelfCard> createState() => _ShelfCardState();
}

class _ShelfCardState extends State<_ShelfCard> {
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
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      transform: Matrix4.translationValues(0, _hover ? -4 : 0, 0),
                      child: BookCover(url: item.book.cover, title: item.book.title, radius: 9),
                    ),
                  ),
                  if (off != null)
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: off.state == OfflineState.done ? c.accent : Colors.black.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          off.state == OfflineState.done ? '离线' : '${off.percent}%',
                          style: TextStyle(fontSize: 10, color: c.onAccent),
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
            const SizedBox(height: 8),
            Text(item.book.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: serifStyle(size: 13.5, color: c.textPrimary)),
            const SizedBox(height: 2),
            Text(
              item.book.author,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.5, color: c.textSecondary),
            ),
            if (item.lastReadChapterTitle.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(
                  '读到：${item.lastReadChapterTitle}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10.5, color: c.accent.withValues(alpha: 0.85)),
                ),
              )
            else if (item.progress > 0)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text('已读 ${(item.progress * 100).round()}%', style: TextStyle(fontSize: 10.5, color: c.textSecondary)),
              ),
          ],
        ),
      ),
    );
  }
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({required this.item, required this.when, required this.onTap});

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
          Expanded(child: BookCover(url: item.book.cover, title: item.book.title, radius: 9)),
          const SizedBox(height: 8),
          Text(item.book.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: serifStyle(size: 13.5, color: c.textPrimary)),
          const SizedBox(height: 2),
          Text(item.book.author, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: c.textSecondary)),
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(
              item.lastReadChapterId.isEmpty ? '书封页' : '读到：${item.lastReadChapterTitle.isEmpty ? '上次的位置' : item.lastReadChapterTitle}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10.5, color: item.lastReadChapterId.isEmpty ? c.textSecondary : c.accent.withValues(alpha: 0.85)),
            ),
          ),
          if (when.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Text(when, style: TextStyle(fontSize: 10, color: c.textSecondary.withValues(alpha: 0.8))),
            ),
        ],
      ),
    );
  }
}

class _OfflineCard extends StatelessWidget {
  const _OfflineCard({required this.item, required this.onTap, required this.onDelete});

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
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(child: BookCover(url: item.cover, title: item.title, radius: 9)),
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
          const SizedBox(height: 8),
          Text(item.title.isEmpty ? item.bookId : item.title,
              maxLines: 1, overflow: TextOverflow.ellipsis, style: serifStyle(size: 13.5, color: c.textPrimary)),
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              '$_stateText${item.failed > 0 && item.state != OfflineState.downloading ? ' · ${item.failed} 章未取到' : ''}',
              style: TextStyle(fontSize: 11, color: c.textSecondary),
            ),
          ),
          const SizedBox(height: 5),
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              value: item.percent / 100,
              minHeight: 3,
              backgroundColor: c.bgCard,
              valueColor: AlwaysStoppedAnimation(c.accent),
            ),
          ),
          const SizedBox(height: 4),
          Text('${item.done} / ${item.total} 章 · ${item.percent}%', style: TextStyle(fontSize: 10.5, color: c.textSecondary)),
        ],
      ),
    );
  }
}
