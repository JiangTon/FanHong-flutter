import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fanhong/data/repositories/hongguo_repository.dart';
import 'package:fanhong/data/sources/fanqie/hongguo_web_api.dart';

/// 短剧内置链路复核：分类 → 榜单 → 搜索 → 详情 → 播放地址。
/// 全部在应用内直连红果官网，不需要任何外部服务。
void main() {
  final live = Platform.environment['FANQIE_LIVE'] == '1';

  test('官网分类 → 榜单 → 搜索 → 详情 → 播放地址（内置）', () async {
    final home = await HongguoRepository.instance.category();
    print('分类 ${home.items.length} 部，第 ${home.page}/${home.totalPages} 页，共 ${home.total}');
    for (final d in home.items.take(3)) {
      print('  ${d.title} | ${d.episodeCount} 集 | ${d.score}分 | id=${d.id}');
    }
    expect(home.items, isNotEmpty, reason: '官网分类为空，检查接口或网络');

    final rank = await HongguoRepository.instance.rank('hot-drama');
    print('热播榜 ${rank.items.length} 部，第一：${rank.items.first.title} #${rank.items.first.rank}');
    expect(rank.items, isNotEmpty);

    final search = await HongguoRepository.instance.search('总裁');
    print('搜索 ${search.items.length} 部，第一：${search.items.first.title}');
    expect(search.items, isNotEmpty);

    final detail = await HongguoRepository.instance.detail(home.items.first.id);
    final episodes = HongguoRepository.instance.episodes(detail);
    print('详情 ${detail.title}，${episodes.length} 集，第一集 ${episodes.first.id}');
    expect(episodes, isNotEmpty);

    final url = await HongguoRepository.instance.playUrl(episodes.first.id);
    print('播放地址: ${url == null ? "NULL" : url.substring(0, url.length > 90 ? 90 : url.length)}…');
    expect(url, isNotNull);
    expect(url, startsWith('https://'));
    expect(HongguoWebApi.playerUrl(detail.id), contains('/player/'));
  }, timeout: const Timeout(Duration(minutes: 2)), skip: live ? false : '需要 FANQIE_LIVE=1');
}
