/// 红果官网 SSR 解析器单测：用真实页面结构的精简片段，不依赖网络。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:fanhong/data/sources/fanqie/hongguo_web_api.dart';
import 'package:fanhong/data/models/drama.dart';

void main() {
  group('_ROUTER_DATA 提取', () {
    test('能从含多次标记引用的 HTML 里抠出第一个赋值对象', () {
      const html = r'''<!doctype html><html><head>
<script>_ROUTER_DATA = {"loaderData":{"category_$":{"recommendList":[{"series_id":"123","series_name":"测试剧"}],"pagination":{"pageNum":1,"totalPages":3,"total":800}}},"errors":null}</script>
<script>function f(){_ROUTER_DATA[0]; var s="{not json}";}</script>
<div data-x="}">{</div></html>''';
      final data = HongguoWebApi.extractRouterData(html);
      expect(data, isNotNull);
      final loader = data!['loaderData'] as Map;
      final cat = loader['category_\$'] as Map;
      expect((cat['recommendList'] as List).length, 1);
      expect((cat['pagination'] as Map)['totalPages'], 3);
    });

    test('字符串里的花括号与转义引号不会提前截断', () {
      const html = r'''<script>_ROUTER_DATA = {"loaderData":{"detail_page":{"seriesDetail":{"series_intro":"他说\"这是{一}部\"剧","vid_list":["v1_a"]}}}}</script>''';
      final data = HongguoWebApi.extractRouterData(html);
      expect(data, isNotNull);
      final node = (data!['loaderData'] as Map)['detail_page'] as Map;
      final detail = node['seriesDetail'] as Map;
      expect(detail['series_intro'], '他说"这是{一}部"剧');
      expect(detail['vid_list'], ['v1_a']);
    });

    test('没有标记或 JSON 不完整时返回 null', () {
      expect(HongguoWebApi.extractRouterData('<html></html>'), isNull);
      expect(HongguoWebApi.extractRouterData('<script>_ROUTER_DATA = {"a":1'), isNull);
    });
  });

  group('Drama 官网字段', () {
    test('新增字段可序列化往返，旧 JSON 仍能读', () {
      final drama = Drama(
        id: '7710503618658454553',
        title: '初见玫瑰',
        source: 'web',
        score: '9.4',
        heatText: '7949万热度',
        tags: const ['爱情', '都市爱情'],
        rank: 1,
        vids: const ['v1_abc', 'v1_def'],
        webPath: '/player/7710503618658454553',
      );
      final back = Drama.fromJson(drama.toJson());
      expect(back.isWeb, isTrue);
      expect(back.score, '9.4');
      expect(back.rank, 1);
      expect(back.vids, ['v1_abc', 'v1_def']);
      expect(back.playerUrl, 'https://hongguoduanju.com/player/7710503618658454553');
      expect(back.cardSubtitle, '7949万热度');

      final legacy = Drama.fromJson({'id': '1', 'title': '老数据'});
      expect(legacy.isWeb, isFalse);
      expect(legacy.source, 'app');
      expect(legacy.tags, isEmpty);
      expect(legacy.vids, isEmpty);
      expect(legacy.playerUrl, 'https://hongguoduanju.com/player/1');
    });
  });

  group('榜单与播放页', () {
    test('榜单路由白名单齐全，播放页链接拼装正确', () {
      expect(HongguoRank.all.length, 4);
      expect(HongguoRank.all.map((e) => e.id), contains('hot-drama'));
      expect(HongguoWebApi.playerUrl('abc'), 'https://hongguoduanju.com/player/abc');
      expect(HongguoWebApi.detailUrl('abc'), 'https://hongguoduanju.com/detail?series_id=abc');
    });
  });
}
