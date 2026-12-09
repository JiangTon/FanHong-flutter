/// 书架排序：最近读过的排前面。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:fanhong/data/models/book.dart';
import 'package:fanhong/data/models/library.dart';
import 'package:fanhong/features/bookshelf/bookshelf_page.dart';

BookshelfItem item(
  String id, {
  String readChapter = '',
  required String addedAt,
  required String updatedAt,
}) =>
    BookshelfItem(
      book: Book(id: id, title: '书$id'),
      lastReadChapterId: readChapter,
      addedAt: addedAt,
      updatedAt: updatedAt,
    );

void main() {
  test('读过的书按最后阅读时间倒序', () {
    final items = [
      item('a', readChapter: 'c1', addedAt: '2026-01-01T00:00:00Z', updatedAt: '2026-01-05T00:00:00Z'),
      item('b', readChapter: 'c1', addedAt: '2026-01-01T00:00:00Z', updatedAt: '2026-01-09T00:00:00Z'),
      item('c', readChapter: 'c1', addedAt: '2026-01-01T00:00:00Z', updatedAt: '2026-01-07T00:00:00Z'),
    ];
    final sorted = sortByRecentReading(items).map((e) => e.book.id).toList();
    expect(sorted, ['b', 'c', 'a']);
  });

  test('没读过的排在读过的后面，彼此按加入时间倒序', () {
    final items = [
      item('unreadOld', addedAt: '2026-01-02T00:00:00Z', updatedAt: '2026-01-02T00:00:00Z'),
      item('readOld', readChapter: 'c1', addedAt: '2025-12-01T00:00:00Z', updatedAt: '2026-01-03T00:00:00Z'),
      item('unreadNew', addedAt: '2026-01-08T00:00:00Z', updatedAt: '2026-01-08T00:00:00Z'),
    ];
    final sorted = sortByRecentReading(items).map((e) => e.book.id).toList();
    expect(sorted, ['readOld', 'unreadNew', 'unreadOld']);
  });

  test('不改动传入的列表', () {
    final items = [
      item('a', addedAt: '2026-01-01T00:00:00Z', updatedAt: '2026-01-01T00:00:00Z'),
      item('b', readChapter: 'c1', addedAt: '2026-01-02T00:00:00Z', updatedAt: '2026-01-02T00:00:00Z'),
    ];
    sortByRecentReading(items);
    expect(items.map((e) => e.book.id).toList(), ['a', 'b']);
  });
}
