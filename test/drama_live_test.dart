import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fanqie_story/core/storage/paths.dart';
import 'package:fanqie_story/data/repositories/drama_repository.dart';
import 'package:fanqie_story/data/sources/fanqie/drama_api.dart';

void main() {
  final live = Platform.environment['FANQIE_LIVE'] == '1';

  setUpAll(() async {
    final dir = await Directory.systemTemp.createTemp('fanqie_drama_live_');
    await AppPaths.forTesting(dir);
    // 注意：不要复用 App 端已注册的 device.json。短剧走的是网页同源挂载口
    // （fanqienovel.com/reading），旧设备在那里会拿到空响应，让测试自己注册一台。
    expect(dir.existsSync(), isTrue);
  });

  test('短剧搜索 → 详情 → 剧集 → 单集视频', () async {
    final res = await DramaApi.instance.search('总裁');
    print('搜索命中 ${res.list.length} 部，hasMore=${res.hasMore} passback=${res.passback}');
    expect(res.list, isNotEmpty, reason: '短剧搜索为空，检查接口或网络');

    for (final d in res.list.take(4)) {
      print('  ${d.title} | ${d.category} | ${d.episodeCount} 集 | ${d.playCountText} | id=${d.id}');
    }
    // 预约中的剧没有剧集，挑一部已上线的来验证整条链路
    final playable = res.list.where((d) => d.episodeCount > 0).toList();
    print('其中已上线 ${playable.length} 部');
    final first = playable.isNotEmpty ? playable.first : res.list.first;

    final detail = await DramaApi.instance.detail(first.id);
    print('详情：${detail.title} | 分类=${detail.category} | 集数=${detail.episodeCount} '
        '| 主演=${detail.role} | 出品=${detail.producer}');
    print('简介：${detail.intro.substring(0, detail.intro.length > 60 ? 60 : detail.intro.length)}…');
    expect(detail.title, isNotEmpty);

    final episodes = await DramaApi.instance.episodes(first.id);
    print('剧集 ${episodes.length} 集，前三个：${episodes.take(3).map((e) => e.label).join(' / ')}');
    expect(episodes, isNotEmpty);

    final video = await DramaApi.instance.video(episodes.first.id, first.id);
    if (video == null) {
      print('第一集没有视频模型（可能是会员集）');
      final alt = episodes.length > 1 ? await DramaApi.instance.video(episodes[1].id, first.id) : null;
      print('第二集：${alt?.vid ?? '也没有'}');
    } else {
      print('第一集视频：vid=${video.vid} 时长=${video.durationText} '
          '清晰度=${video.qualityText} 画面=${video.width}x${video.height}');
      expect(video.vid, isNotEmpty);
      expect(video.sizes, isNotEmpty);
    }
  }, skip: live ? false : '需要 FANQIE_LIVE=1');

  test('短剧推荐能聚合出结果', () async {
    final list = await DramaRepository.instance.featured();
    print('推荐 ${list.length} 部');
    for (final d in list.take(5)) {
      print('  ${d.title} | ${d.playCountText} | ${d.episodeCount} 集');
    }
    expect(list, isNotEmpty);
  }, skip: live ? false : '需要 FANQIE_LIVE=1');
}
