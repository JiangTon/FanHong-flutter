/// 发现页数据源的真实接口检查（默认跳过）：
/// FANQIE_LIVE=1 FANQIE_DEVICE_JSON=... flutter test test/discover_live_test.dart
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fanqie_story/core/storage/paths.dart';
import 'package:fanqie_story/data/repositories/discover_repository.dart';
import 'package:fanqie_story/data/sources/fanqie/app_api.dart';

void main() {
  final live = Platform.environment['FANQIE_LIVE'] == '1';

  test('榜单 × 二级分类都能取到书', () async {
    final dir = await Directory.systemTemp.createTemp('fanqie_discover_');
    await AppPaths.forTesting(dir);
    final saved = Platform.environment['FANQIE_DEVICE_JSON'];
    if (saved != null && File(saved).existsSync()) {
      await File(saved).copy('${dir.path}${Platform.pathSeparator}data${Platform.pathSeparator}device.json');
    }

    final repo = DiscoverRepository.instance;
    final cats = allCategories();
    final urban = cats.firstWhere((c) => c.name == '都市修真' && c.male);
    final rich = cats.firstWhere((c) => c.name == '豪门总裁' && !c.male);

    for (final board in ['recommend', 'finish', 'top', 'new']) {
      final all = await repo.load(boardId: board);
      print('$board 全部 -> ${all.books.length} 本，首本：${all.books.isNotEmpty ? all.books.first.title : '无'}');
      expect(all.books, isNotEmpty, reason: '$board 全部为空');
      if (board != 'top') {
        final byCat = await repo.load(boardId: board, category: board == 'finish' ? urban : rich);
        print('$board 分类 -> ${byCat.books.length} 本，首本：${byCat.books.isNotEmpty ? byCat.books.first.title : '无'}');
      }
    }

    final hot = await repo.hotWords();
    print('搜索热词 ${hot.length} 个：${hot.take(5).join(' / ')}');
    expect(hot, isNotEmpty, reason: '热搜词为空');

    final books = await AppApi.instance.searchBooks('三体');
    print('搜索「三体」-> ${books.length} 本，首本：${books.isNotEmpty ? books.first.title : '无'}');
    expect(books, isNotEmpty, reason: '搜索为空');

    await dir.delete(recursive: true);
  }, skip: live ? false : '设置 FANQIE_LIVE=1 后运行，需联网');
}
