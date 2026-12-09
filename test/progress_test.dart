/// 阅读进度落盘：书架里要记住「读到哪一章、章内哪一段」。
///
/// 回归的是这两个坑：
/// 1. `savePosition` 的条件写反（`!=` + `||`），首次阅读时章号为空，
///    一进来就 return，`lastReadParaIndex` 从来没写进 bookshelf.json；
/// 2. 只换章不滚动时没人调 `updateProgress`，章号一直为空，
///    下次打开只能回到第一章。
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fanhong/core/storage/paths.dart';
import 'package:fanhong/data/models/book.dart';
import 'package:fanhong/data/models/library.dart';
import 'package:fanhong/data/repositories/bookshelf_repository.dart';

void main() {
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('fanhong_progress_');
    await AppPaths.forTesting(root);
    BookshelfRepository.instance.items
      ..clear()
      ..add(BookshelfItem(
        book: Book(id: 'b1', title: '测试书', author: '作者'),
        addedAt: '2026-01-01T00:00:00Z',
        updatedAt: '2026-01-01T00:00:00Z',
      ));
  });

  tearDown(() async {
    BookshelfRepository.instance.items.clear();
    if (await root.exists()) {
      try {
        await root.delete(recursive: true);
      } catch (_) {}
    }
  });

  List<dynamic> readShelf() {
    final file = File(AppPaths.instance.dataFile('bookshelf.json'));
    if (!file.existsSync()) return const [];
    return jsonDecode(file.readAsStringSync()) as List<dynamic>;
  }

  test('章号为空时也要写进章内位置（首次阅读）', () async {
    final shelf = BookshelfRepository.instance;
    expect(shelf.itemOf('b1')!.lastReadChapterId, isEmpty);

    await shelf.savePosition('b1', 'c1', 12);

    expect(shelf.itemOf('b1')!.lastReadChapterId, 'c1');
    expect(shelf.itemOf('b1')!.lastReadParaIndex, 12);
    final disk = readShelf().first as Map<String, dynamic>;
    expect(disk['lastReadChapterId'], 'c1');
    expect(disk['lastReadParaIndex'], 12);
  });

  test('换章记进度后，章内位置仍能继续更新', () async {
    final shelf = BookshelfRepository.instance;
    await shelf.updateProgress('b1', 'c9', '第9章', 8, 100);
    expect(shelf.itemOf('b1')!.lastReadChapterId, 'c9');
    expect(shelf.itemOf('b1')!.progress, closeTo(0.09, 0.0001));

    await shelf.savePosition('b1', 'c9', 27);
    expect(shelf.itemOf('b1')!.lastReadParaIndex, 27);
    expect((readShelf().first as Map<String, dynamic>)['lastReadParaIndex'], 27);
  });

  test('同一章同一段不重复写盘', () async {
    final shelf = BookshelfRepository.instance;
    await shelf.savePosition('b1', 'c1', 5);
    final before = File(AppPaths.instance.dataFile('bookshelf.json')).lastModifiedSync();
    await Future<void>.delayed(const Duration(milliseconds: 30));
    await shelf.savePosition('b1', 'c1', 5);
    final after = File(AppPaths.instance.dataFile('bookshelf.json')).lastModifiedSync();
    expect(after, before);
  });
}
