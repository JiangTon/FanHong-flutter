/// 翻页模式：按版心尺寸把一章切成多页，横向翻页，跨章连续。
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../data/models/book.dart';
import '../../data/models/library.dart';

class PageSlice {
  PageSlice({required this.paragraphs, this.showTitle = false});
  final List<({String text, int line})> paragraphs;
  final bool showTitle;
}

/// 把一章正文切成页。用 TextPainter 实测每段高度，逐段累加，放不下就换页。
List<PageSlice> paginate({
  required String content,
  required ReaderSettings settings,
  required TextStyle style,
  required double maxWidth,
  required double maxHeight,
  required String title,
}) {
  final paragraphs = splitParagraphs(content);
  if (paragraphs.isEmpty) return [];

  final pages = <PageSlice>[];
  var current = <({String text, int line})>[];
  var used = 0.0;
  var first = true;

  final titleStyle = style.copyWith(fontSize: settings.fontSize * 1.35, fontWeight: FontWeight.w600, height: 1.4);
  final titlePainter = TextPainter(
    text: TextSpan(text: title, style: titleStyle),
    textDirection: TextDirection.ltr,
    maxLines: 2,
  )..layout(maxWidth: maxWidth);
  final titleHeight = titlePainter.height + settings.fontSize * 2.2;

  double measure(String text) {
    final painter = TextPainter(
      text: TextSpan(text: _decorate(text, settings), style: style),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: maxWidth);
    return painter.height;
  }

  void flush() {
    if (current.isEmpty) return;
    pages.add(PageSlice(paragraphs: current, showTitle: first));
    first = false;
    current = [];
    used = 0;
  }

  for (final p in paragraphs) {
    var text = p.text;
    var line = p.line;
    var height = measure(text);
    final available = first ? maxHeight - titleHeight : maxHeight;

    if (height > available) {
      // 单段比一页还高（多半是长段落）：按字符切
      var rest = text;
      if (current.isNotEmpty) flush();
      while (rest.isNotEmpty) {
        final room = maxHeight - used - (first ? titleHeight : 0);
        var lo = 1;
        var hi = rest.length;
        var best = 1;
        while (lo <= hi) {
          final mid = (lo + hi) ~/ 2;
          if (measure(rest.substring(0, mid)) <= room) {
            best = mid;
            lo = mid + 1;
          } else {
            hi = mid - 1;
          }
        }
        final head = rest.substring(0, math.min(best, rest.length));
        current.add((text: head, line: line));
        used += measure(head);
        rest = rest.substring(head.length);
        if (rest.isNotEmpty) flush();
        line = line;
      }
      continue;
    }

    final spacing = settings.paraSpacing * settings.fontSize;
    if (used + height + (current.isEmpty ? 0 : spacing) > available) {
      flush();
      height = measure(text);
    }
    current.add((text: text, line: line));
    used += height + (current.isEmpty ? 0 : spacing);
  }
  flush();
  return pages.isEmpty ? [PageSlice(paragraphs: paragraphs, showTitle: true)] : pages;
}

String _decorate(String text, ReaderSettings settings) => settings.indent ? '　　$text' : text;

class PagedView extends StatelessWidget {
  const PagedView({
    super.key,
    required this.pages,
    required this.settings,
    required this.style,
    required this.colors,
    required this.title,
    required this.controller,
    required this.onPageChanged,
  });

  final List<PageSlice> pages;
  final ReaderSettings settings;
  final TextStyle style;
  final ({Color bg, Color text, Color secondary, Color border, Color accent}) colors;
  final String title;
  final PageController controller;
  final ValueChanged<int> onPageChanged;

  @override
  Widget build(BuildContext context) {
    return PageView.builder(
      controller: controller,
      itemCount: pages.length,
      onPageChanged: onPageChanged,
      itemBuilder: (context, i) {
        final page = pages[i];
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (page.showTitle)
                Padding(
                  padding: EdgeInsets.only(bottom: settings.fontSize * 1.1),
                  child: Text(
                    title,
                    style: style.copyWith(fontSize: settings.fontSize * 1.35, fontWeight: FontWeight.w600, height: 1.4),
                  ),
                ),
              for (final p in page.paragraphs)
                Padding(
                  padding: EdgeInsets.only(bottom: settings.paraSpacing * settings.fontSize),
                  child: Text(
                    _decorate(p.text, settings),
                    style: style,
                    textAlign: TextAlign.justify,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
