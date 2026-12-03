import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fanqie_story/core/storage/paths.dart';
import 'package:fanqie_story/data/sources/fanqie/audio_api.dart';
import 'package:fanqie_story/data/services/audio_cache.dart';

/// 真实接口检查（会联网、会下载一章音频，约 7 MB），默认跳过：
/// `FANQIE_LIVE=1 flutter test test/audio_live_test.dart`
void main() {
  final live = Platform.environment['FANQIE_LIVE'] == '1';

  setUpAll(() async {
    final dir = await Directory.systemTemp.createTemp('fanqie_audio_live_');
    await AppPaths.forTesting(dir);
    final saved = Platform.environment['FANQIE_DEVICE_JSON'];
    if (saved != null && File(saved).existsSync()) {
      await File(saved).copy('${dir.path}${Platform.pathSeparator}data${Platform.pathSeparator}device.json');
    }
  });

  test('音色 → 音频地址 → 时间轴 → 解密落盘', () async {
    const book = '7664223626782067737';
    const chapter = '7664223667911410201';

    final tones = await AudioApi.instance.tones(book);
    expect(tones, isNotEmpty, reason: '这本书应当有音色');
    print('音色 ${tones.length} 个：${tones.map((t) => t.title).take(4).join(' / ')}');

    final tts = tones.firstWhere((t) => !t.isNarrator);
    final track = await AudioApi.instance.ttsTrack(bookId: book, chapterId: chapter, toneId: tts.toneId);
    expect(track.url, isNotEmpty);
    expect(track.points, isNotEmpty, reason: 'AI 朗读应当带章节时间轴');
    print('时间轴 ${track.points.length} 段，首段 ${track.points.first.start}~${track.points.first.end}ms');
    if (track.isEncrypted) {
      expect(track.key, isNotNull, reason: '加密音源必须带解密密钥');
    }

    final file = await AudioClipCache.instance.prepare(track);
    expect(file.existsSync(), isTrue);
    expect(file.lengthSync(), greaterThan(1024 * 1024), reason: '一章音频应有数 MB');

    // 解密后应当是没有 senc 的普通 MP4
    final bytes = await file.readAsBytes();
    expect(_indexOf(bytes, 'senc'.codeUnits), -1, reason: '加密盒子应被清掉');
    expect(_indexOf(bytes, 'mdat'.codeUnits), greaterThan(0));
    print('落盘 ${(file.lengthSync() / 1048576).toStringAsFixed(1)} MB → ${file.path}');
  }, skip: live ? false : '需要 FANQIE_LIVE=1', timeout: const Timeout(Duration(minutes: 3)));
}

int _indexOf(List<int> haystack, List<int> needle) {
  outer:
  for (var i = 0; i + needle.length <= haystack.length; i++) {
    for (var j = 0; j < needle.length; j++) {
      if (haystack[i + j] != needle[j]) continue outer;
    }
    return i;
  }
  return -1;
}
