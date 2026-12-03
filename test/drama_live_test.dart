import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fanhong/data/repositories/hongguo_repository.dart';
import 'package:fanhong/data/sources/fanqie/hongguo_web_api.dart';

/// 短剧整条链路的联网复核：分类 → 榜单 → 搜索 → 详情 → 分集。
/// 全部走红果官网（UI 实际使用的通道），不需要任何签名或设备注册。
void main() {
  final live = Platform.environment['FANQIE_LIVE'] == '1';

  test('官网分类推荐与榜单', () async {
    final category = await HongguoWebApi.instance.category();
    print('分类 ${category.items.length} 部，第 ${category.page}/${category.totalPages} 页，共 ${category.total}');
    for (final d in category.items.take(3)) {
      print('  ${d.title} | ${d.score} 分 | ${d.episodeCount} 集 | id=${d.id}');
    }
    expect(category.items, isNotEmpty, reason: '官网分类为空，检查接口或页面结构');

    final rank = await HongguoWebApi.instance.rank('hot-drama');
    print('热播榜 ${rank.items.length} 部：${rank.items.take(3).map((d) => '#${d.rank} ${d.title}').join(' / ')}');
    expect(rank.items, isNotEmpty);
  }, skip: live ? false : '需要 FANQIE_LIVE=1');

  test('官网搜索 → 详情 → 分集', () async {
    final result = await HongguoWebApi.instance.search('总裁');
    print('搜索命中 ${result.items.length} 部，第 ${result.page}/${result.totalPages} 页，共 ${result.total}');
    for (final d in result.items.take(3)) {
      print('  ${d.title} | ${d.score} 分 | ${d.episodeCount} 集 | id=${d.id}');
    }
    expect(result.items, isNotEmpty, reason: '官网搜索为空，检查 /api/search/result');

    final first = result.items.first;
    final detail = await HongguoRepository.instance.detail(first.id, preview: first);
    print('详情：${detail.title} | 题材=${detail.category} | 集数=${detail.episodeCount} | 主演=${detail.roles.take(3).join('、')}');
    expect(detail.title, isNotEmpty);

    final episodes = HongguoRepository.instance.episodes(detail);
    print('可看分集 ${episodes.length} 集，前三个 vid：${episodes.take(3).map((e) => e.id).join(' / ')}');
    expect(episodes, isNotEmpty);
    expect(episodes.first.id, isNotEmpty);
    expect(HongguoWebApi.playerUrl(detail.id), contains('/player/'));
  }, skip: live ? false : '需要 FANQIE_LIVE=1');
}
