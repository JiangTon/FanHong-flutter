/// 阅读页左侧目录与书签抽屉。
library;

import 'package:flutter/material.dart';

import '../../data/models/book.dart';
import '../../data/models/library.dart';
import '../../ui/theme/app_theme.dart';

class TocDrawer extends StatefulWidget {
  const TocDrawer({
    super.key,
    required this.bookTitle,
    required this.chapters,
    required this.currentId,
    required this.bookmarks,
    required this.colors,
    required this.onSelect,
    required this.onSelectBookmark,
    required this.onRemoveBookmark,
    required this.onClose,
  });

  final String bookTitle;
  final List<Chapter> chapters;
  final String currentId;
  final List<Bookmark> bookmarks;
  final ({Color bg, Color text, Color secondary, Color border, Color accent}) colors;
  final ValueChanged<Chapter> onSelect;
  final ValueChanged<Bookmark> onSelectBookmark;
  final ValueChanged<Bookmark> onRemoveBookmark;
  final VoidCallback onClose;

  @override
  State<TocDrawer> createState() => _TocDrawerState();
}

class _TocDrawerState extends State<TocDrawer> {
  bool _marks = false;
  String _query = '';
  late final TextEditingController _controller = TextEditingController();
  late final ScrollController _scroll = ScrollController();
  static const double _rowHeight = 40;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _centerOnCurrent());
  }

  @override
  void dispose() {
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _centerOnCurrent() {
    final i = widget.chapters.indexWhere((c) => c.id == widget.currentId);
    if (i < 0 || !_scroll.hasClients) return;
    final target = i * _rowHeight - (MediaQuery.sizeOf(context).height - 140) / 2 + _rowHeight / 2;
    _scroll.jumpTo(target.clamp(0, _scroll.position.maxScrollExtent));
  }

  List<({Chapter chapter, int no})> get _filtered {
    final q = _query.trim();
    final all = [for (var i = 0; i < widget.chapters.length; i++) (chapter: widget.chapters[i], no: i + 1)];
    if (q.isEmpty) return all;
    return all.where((e) => e.chapter.title.contains(q) || '${e.no}' == q).toList();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.colors;
    final list = _filtered;
    return Container(
      width: 340,
      decoration: BoxDecoration(
        color: Color.alphaBlend(Colors.white.withValues(alpha: 0.5), c.bg),
        border: Border(right: BorderSide(color: c.border)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.20), blurRadius: 44, offset: const Offset(10, 0))],
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 12, 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.bookTitle.isEmpty ? '目录' : widget.bookTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: serifStyle(size: 14, color: c.text),
                  ),
                ),
                GestureDetector(onTap: widget.onClose, child: Icon(Icons.close, size: 16, color: c.secondary)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                _tab('目录', !_marks, () => setState(() => _marks = false)),
                const SizedBox(width: 4),
                _tab('书签${widget.bookmarks.isEmpty ? '' : ' ${widget.bookmarks.length}'}', _marks, () => setState(() => _marks = true)),
              ],
            ),
          ),
          const SizedBox(height: 8),
          if (_marks)
            Expanded(child: _bookmarkList())
          else ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SizedBox(
                height: 36,
                child: TextField(
                  controller: _controller,
                  onChanged: (v) {
                    setState(() => _query = v);
                    if (_scroll.hasClients) _scroll.jumpTo(0);
                  },
                  style: TextStyle(fontSize: 12, color: c.text),
                  decoration: InputDecoration(
                    hintText: '共 ${widget.chapters.length} 章，搜索章节名或序号',
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    fillColor: c.bg.withValues(alpha: 0.6),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: list.isEmpty
                  ? Center(child: Text('没有匹配的章节', style: TextStyle(fontSize: 12, color: c.secondary)))
                  : ListView.builder(
                      controller: _scroll,
                      itemExtent: _rowHeight,
                      itemCount: list.length,
                      itemBuilder: (context, i) {
                        final e = list[i];
                        final active = e.chapter.id == widget.currentId;
                        return GestureDetector(
                          onTap: () => widget.onSelect(e.chapter),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            color: active ? c.accent.withValues(alpha: 0.08) : Colors.transparent,
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    e.chapter.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 12.5, color: active ? c.accent : c.text.withValues(alpha: 0.86)),
                                  ),
                                ),
                                if (e.chapter.isVip) Icon(Icons.lock_outline, size: 11, color: c.secondary),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _tab(String label, bool active, VoidCallback onTap) {
    final c = widget.colors;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: active ? c.accent.withValues(alpha: 0.12) : Colors.transparent,
          borderRadius: BorderRadius.circular(5),
        ),
        child: Text(label, style: TextStyle(fontSize: 11.5, color: active ? c.accent : c.secondary)),
      ),
    );
  }

  Widget _bookmarkList() {
    final c = widget.colors;
    if (widget.bookmarks.isEmpty) {
      return Center(
        child: Text(
          '还没有书签\n阅读时按 B 或点顶栏的书签按钮添加',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: c.secondary, height: 1.7),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 20),
      itemCount: widget.bookmarks.length,
      itemBuilder: (context, i) {
        final b = widget.bookmarks[i];
        return _BookmarkRow(
          bookmark: b,
          colors: c,
          onTap: () => widget.onSelectBookmark(b),
          onRemove: () => widget.onRemoveBookmark(b),
        );
      },
    );
  }
}

class _BookmarkRow extends StatefulWidget {
  const _BookmarkRow({required this.bookmark, required this.colors, required this.onTap, required this.onRemove});

  final Bookmark bookmark;
  final ({Color bg, Color text, Color secondary, Color border, Color accent}) colors;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  State<_BookmarkRow> createState() => _BookmarkRowState();
}

class _BookmarkRowState extends State<_BookmarkRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.colors;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          color: _hover ? c.accent.withValues(alpha: 0.05) : Colors.transparent,
          padding: const EdgeInsets.fromLTRB(20, 9, 36, 9),
          child: Stack(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(widget.bookmark.chapterTitle,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: c.accent)),
                  const SizedBox(height: 3),
                  Text(
                    widget.bookmark.excerpt.isEmpty ? '章首' : widget.bookmark.excerpt,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: serifStyle(size: 13, color: c.text),
                  ),
                ],
              ),
              if (_hover)
                Positioned(
                  right: 0,
                  top: 6,
                  child: GestureDetector(
                    onTap: widget.onRemove,
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(Icons.close, size: 12, color: c.secondary),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
