/// 摸鱼模式：只显示正文的浮层，半透明底色、可调字号与深浅字，窗口置顶。
///
/// 桌面端的原生独立透明小窗需要额外的多窗口能力，这里用同窗口内的浮层实现同样
/// 的操作方式：进入后只剩正文，鼠标移到上下边缘出现控制条，Esc 退出。
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/desktop_window.dart';

import '../../app/navigation.dart';
import '../../data/models/book.dart';
import '../../data/repositories/catalog_repository.dart';
import '../../data/repositories/chapter_repository.dart';
import '../../data/repositories/settings_repository.dart';
import '../../data/repositories/local_library.dart';

class MoyuPage extends StatefulWidget {
  const MoyuPage({super.key, required this.bookId, required this.chapterId, required this.para});

  final String bookId;
  final String chapterId;
  final int para;

  @override
  State<MoyuPage> createState() => _MoyuPageState();
}

class _MoyuPageState extends State<MoyuPage> {
  List<Chapter> _chapters = const [];
  final List<(Chapter, List<({String text, int line})>)> _sections = [];
  final ScrollController _scroll = ScrollController();
  bool _hover = false;
  bool _loading = true;
  double _opacity = 0.92;
  double _fontSize = 15;
  bool _light = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _setup();
    DesktopWindow.setAlwaysOnTop(true);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _scroll.dispose();
    DesktopWindow.setAlwaysOnTop(false);
    super.dispose();
  }

  Future<void> _setup() async {
    final settings = context.read<SettingsRepository>().reader;
    List<Chapter> chapters = await CatalogRepository.instance.chapters(widget.bookId);
    if (chapters.isEmpty) chapters = LocalLibrary.instance.chaptersOf(widget.bookId);
    var index = chapters.indexWhere((c) => c.id == widget.chapterId);
    if (index < 0) index = 0;
    if (!mounted) return;
    setState(() {
      _chapters = chapters;
      _fontSize = (settings.fontSize - 3).clamp(12, 24).toDouble();
    });
    if (chapters.isNotEmpty) await _append(chapters[index], initial: true);
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _append(Chapter chapter, {bool initial = false}) async {
    try {
      final data = await ChapterRepository.instance.get(chapter.id);
      if (!mounted) return;
      setState(() {
        _sections.add((chapter, splitParagraphs(data.content)));
      });
      if (initial) {
        final total = _sections.isEmpty ? 0 : _sections.first.$2.length;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !_scroll.hasClients || total == 0) return;
          final ratio = (widget.para / total).clamp(0.0, 0.95);
          _scroll.jumpTo(_scroll.position.maxScrollExtent * ratio);
        });
      }
    } catch (_) {}
  }

  void _onScroll() {
    final last = _sections.isEmpty ? null : _sections.last.$1;
    if (last == null) return;
    final index = _chapters.indexWhere((c) => c.id == last.id);
    if (index >= 0 && index + 1 < _chapters.length) {
      if (_scroll.position.extentAfter < 900 && _sections.length <= index + 1) {
        _append(_chapters[index + 1]);
      }
    }
  }

  void _exit() {
    popPage();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      _exit();
      return KeyEventResult.handled;
    }
    final page = MediaQuery.sizeOf(context).height - _fontSize * 1.9;
    if (key == LogicalKeyboardKey.arrowDown) {
      _scroll.jumpTo((_scroll.offset + 40).clamp(0, _scroll.position.maxScrollExtent));
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      _scroll.jumpTo((_scroll.offset - 40).clamp(0, _scroll.position.maxScrollExtent));
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.pageDown || key == LogicalKeyboardKey.space) {
      _scroll.jumpTo((_scroll.offset + page).clamp(0, _scroll.position.maxScrollExtent));
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.pageUp) {
      _scroll.jumpTo((_scroll.offset - page).clamp(0, _scroll.position.maxScrollExtent));
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _toggleHover(bool value) {
    _timer?.cancel();
    if (value) {
      setState(() => _hover = true);
    } else {
      _timer = Timer(const Duration(milliseconds: 900), () {
        if (mounted) setState(() => _hover = false);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = Platform.isWindows || Platform.isLinux;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Focus(
        autofocus: true,
        onKeyEvent: _onKey,
        child: MouseRegion(
          onEnter: (_) => _toggleHover(true),
          onExit: (_) => _toggleHover(false),
          child: Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanStart: dark ? (_) => DesktopWindow.startDragging() : null,
                  child: Container(
                    color: () {
                      final base = _light ? const Color(0xFF141413) : const Color(0xFFFAF9F5);
                      return base.withValues(alpha: _opacity);
                    }(),
                    padding: const EdgeInsets.symmetric(horizontal: 48, vertical: 36),
                    child: _loading
                        ? Center(child: Text('加载中…', style: TextStyle(color: _light ? Colors.white70 : Colors.black54, fontSize: 13)))
                        : Scrollbar(
                            controller: _scroll,
                            child: ListView(
                              controller: _scroll,
                              children: [
                                for (final section in _sections) ...[
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 10, top: 18),
                                    child: Text(
                                      section.$1.title,
                                      style: TextStyle(
                                        fontSize: _fontSize * 1.2,
                                        fontWeight: FontWeight.w600,
                                        color: (_light ? Colors.white : Colors.black).withValues(alpha: 0.85),
                                      ),
                                    ),
                                  ),
                                  for (final p in section.$2)
                                    Padding(
                                      padding: EdgeInsets.only(bottom: _fontSize * 0.55),
                                      child: Text(
                                        '　　${p.text}',
                                        style: TextStyle(
                                          fontSize: _fontSize,
                                          height: 1.9,
                                          color: (_light ? Colors.white : const Color(0xFF3D3929)).withValues(alpha: 0.92),
                                        ),
                                      ),
                                    ),
                                ],
                                const SizedBox(height: 120),
                              ],
                            ),
                          ),
                  ),
                ),
              ),
              // 控制条：悬停时出现
              AnimatedPositioned(
                duration: const Duration(milliseconds: 200),
                top: _hover ? 12 : -60,
                left: 0,
                right: 0,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: (_light ? Colors.black : Colors.white).withValues(alpha: 0.86),
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.18), blurRadius: 18, offset: const Offset(0, 6))],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('底色', style: TextStyle(fontSize: 11, color: _light ? Colors.white70 : Colors.black54)),
                        SizedBox(
                          width: 110,
                          child: SliderTheme(
                            data: SliderThemeData(
                              trackHeight: 2,
                              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
                              overlayShape: SliderComponentShape.noOverlay,
                              activeTrackColor: const Color(0xFFC96442),
                              inactiveTrackColor: Colors.grey.withValues(alpha: 0.4),
                            ),
                            child: Slider(
                              min: 0,
                              max: 0.99,
                              value: _opacity,
                              onChanged: (v) => setState(() => _opacity = v),
                            ),
                          ),
                        ),
                        _barButton(_light ? '浅字' : '深字', () => setState(() => _light = !_light)),
                        _barButton('A-', () => setState(() => _fontSize = (_fontSize - 1).clamp(12, 24))),
                        _barButton('A+', () => setState(() => _fontSize = (_fontSize + 1).clamp(12, 24))),
                        _barButton('退出（Esc）', _exit),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                right: 14,
                bottom: 14,
                child: AnimatedOpacity(
                  opacity: _hover ? 1 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: MouseRegion(
                    cursor: SystemMouseCursors.resizeDownRight,
                    child: GestureDetector(
                      onPanStart: dark ? (_) => DesktopWindow.startResizingBottomRight() : null,
                      child: Container(
                        width: 16,
                        height: 16,
                        decoration: BoxDecoration(
                          border: Border(
                            right: BorderSide(color: _light ? Colors.white38 : Colors.black26, width: 2),
                            bottom: BorderSide(color: _light ? Colors.white38 : Colors.black26, width: 2),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _barButton(String label, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Text(label, style: TextStyle(fontSize: 11.5, color: _light ? Colors.white70 : Colors.black54)),
      ),
    );
  }
}
