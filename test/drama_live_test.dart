import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fanhong/data/repositories/hongguo_repository.dart';
import 'package:fanhong/data/sources/fanqie/hongguo_bridge_api.dart';

/// hongguo-web 本地服务整条链路复核：健康检查 → 首页 → 榜单 → 搜索 → 详情 → 播放地址。
/// 需要先启动 hongguo-web（默认 http://127.0.0.1:8787）。
void main() {
  final live = Platform.environment['FANQIE_LIVE'] == '1';

  test('本地服务健康检查', () async {
    final ok = await HongguoBridgeApi.instance.isAvailable();
    print('hongguo-web 可用: $ok (${HongguoBridgeApi.baseUrl})');
    expect(ok, isTrue, reason: '请先启动 hongguo-web 服务');
  }, skip: live ? false : '需要 FANQIE_LIVE=1');

  test('首页 → 榜单 → 搜索 → 详情 → 播放地址', () async {
    final home = await HongguoRepository.instance.category(tid: 'short');
    print('  [step] home ok');
    print('首页 ${home.items.length} 部，hasMore=${home.hasMore}');
    for (final d in home.items.take(3)) {
      print('  ${d.title} | ${d.episodeCount} 集 | ${d.score}分 | id=${d.id}');
    }
    expect(home.items, isNotEmpty);

    final rank = await HongguoRepository.instance.rank('rank_hot');
    print('  [step] rank ok');
    print('热播榜 ${rank.items.length} 部，第一：${rank.items.first.title}');
    expect(rank.items, isNotEmpty);

    final search = await HongguoRepository.instance.search('总裁');
    print('  [step] search ok');
    print('搜索 ${search.items.length} 部，第一：${search.items.first.title}');
    expect(search.items, isNotEmpty);

    final detail = await HongguoRepository.instance.detail(home.items.first.id);
    print('  [step] detail ok');
    final episodes = HongguoRepository.instance.episodes(detail);
    print('详情 ${detail.title}，${episodes.length} 集，第一集 ${episodes.first.id}');
    expect(episodes, isNotEmpty);

    final url = await HongguoRepository.instance.playUrl(episodes.first.id);
    print('  [step] play ok');
    print('播放地址: $url');
    expect(url, isNotNull);
    expect(url, contains('/api/stream/'));
  }, timeout: const Timeout(Duration(minutes: 3)), skip: live ? false : '需要 FANQIE_LIVE=1');
}
