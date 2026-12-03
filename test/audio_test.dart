import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:fanqie_story/data/models/audio.dart';
import 'package:fanqie_story/data/sources/fanqie/crypto/spade.dart';

void main() {
  group('spade 密钥解码', () {
    test('三个真实 encryption_key 都能解出 16 字节密钥', () {
      // 这三条来自实际接口（AI 朗读 tone=97 / 真人主播 tone=0 / tone=1）
      const cases = {
        'kLwe9VKyL89kiBnyYLso91e8LcZ8iy3wYYowxk+4M+hIkAChoQ==': '5351ff31fca204f5cc969c3c94ffc7ab',
        'nLwSwGmNJ/BuvinzeIkpxWeyL/1hhhz6Y4Aa0FabGeBKmQKqqg==': '1fd77f18069c945a186dedfca8336b9c',
        'rLwi+miBEMxchBHJW4MRz0GDPPptshHPbbcj51m3F+VHkg+srA==': 'a03ea64266232476fb91deca68a8596a',
      };
      cases.forEach((b64, expectHex) {
        final key = audioKeyOf(b64);
        expect(key, isNotNull, reason: '应能解出密钥：$b64');
        expect(key!.length, 16);
        final hex = key.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
        expect(hex, expectHex);
      });
    });

    test('坏数据返回 null 而不是抛异常', () {
      expect(audioKeyOf(''), isNull);
      expect(audioKeyOf('不是 base64'), isNull);
      expect(audioKeyOf(base64Encode([1, 2, 3])), isNull);
    });
  });

  group('响应解析', () {
    test('裸数字 id 转字符串，避免丢精度', () {
      final j = decodeAudioJson(
        '{"code":0,"data":{"abook_id":7286937412345678901,"name":"主播A"}}',
      );
      expect(j, isNotNull);
      final data = j!['data'] as Map;
      expect(data['abook_id'], '7286937412345678901');
    });

    test('音色列表：真人主播在前、AI 朗读补「多角色」说明', () {
      final payload = {
        'data': {
          'audio_tones': [
            {'abook_id': '7286937412345678901', 'title': '主播：大斌'},
            {'abook_id': '', 'title': '没有 id 的应被跳过'},
          ],
          'tts_tones': [
            {'id': 97, 'title': '升级版', 'is_multi_tone': true, 'description': '自然流畅'},
            {'id': 4, 'title': '成熟大叔音', 'description': '经典'},
          ],
        },
      };
      final tones = parseAudioTones(payload);
      expect(tones.length, 3);
      expect(tones.first.kind, 'narrator');
      expect(tones.first.title, '大斌');
      expect(tones.first.abookId, '7286937412345678901');
      expect(tones[1].title, '升级版（多角色）');
      expect(tones[1].description, '自然流畅');
      expect(tones[1].toneId, '97');
      expect(tones[1].isNarrator, isFalse);
    });

    test('时间轴：起始/结束毫秒与段落 idx', () {
      final payload = {
        'data': {
          'time_points': [
            {'start_time': 0, 'end_time': 4550, 'start_para': 10000},
            {'start_time': 4550, 'end_time': 8925, 'start_para': 1},
          ],
        },
      };
      final points = parseAudioTimepoints(payload);
      expect(points.length, 2);
      expect(points.first.para, AudioPoint.titlePara);
      expect(points.first.end, 4550);
      expect(points[1].start, 4550);
      expect(points[1].para, 1);
    });

    test('playinfo：拿到地址、加密标记与密钥', () {
      final payload = {
        'data': [
          {
            'main_url': 'https://example.com/a.mp4',
            'backup_url': 'https://example.com/b.mp4',
            'is_encrypt': true,
            'encryption_key': 'kLwe9VKyL89kiBnyYLso91e8LcZ8iy3wYYowxk+4M+hIkAChoQ==',
            'vid': 'v0d801g10000daib3q27dldfl0nji1ag',
          },
        ],
      };
      final info = parseAudioPlayInfo(payload);
      expect(info.url, 'https://example.com/a.mp4');
      expect(info.backupUrl, 'https://example.com/b.mp4');
      expect(info.encrypted, isTrue);
      expect(audioKeyOf(info.keyB64), isNotNull);
    });
  });
}
