/// 听书接口：番茄服务端合成的音频（真人主播 + AI 朗读）。
///
/// 三条接口都挂在 App 网关上，只需匿名设备签名，不需要登录：
/// - `GET  /bookapi/audio/toneinfo/`  本书可用音色
/// - `POST /reader/audio/playinfo/`   一章的音频地址（24 小时有效）
/// - `GET  /reader/audio/timepoint/`  每句对应的段落与起止毫秒
///
/// 两个坑（都实测过）：
/// - **playinfo 只认 POST + JSON 体**。用 GET 打会返回 200 加完全空的响应体，
///   看着像「设备被作废」，其实只是方法不对。
/// - 音源是 **CENC 加密的 MP4**（`is_encrypt: true` + `encryption_key`），
///   下载后要先解密，见 `data/services/cenc.dart`。
///
/// 真人主播和 AI 朗读的时间轴走同一个接口，靠 `req_type` 区分：
/// 1 = AI 朗读（`data.time_points`），3 = 真人主播（`para_match_data`）。
library;

import 'dart:convert';

import '../../../core/jsons.dart';
import '../../models/audio.dart';
import 'app_api.dart';
import 'crypto/spade.dart';

class AudioApi {
  AudioApi._();

  static final AudioApi instance = AudioApi._();

  /// 这些接口的 id 是超过 2^53 的裸数字，直接 jsonDecode 会丢精度，
  /// 所以统一先做一次「裸数字字符串化」再解析。
  Map<String, dynamic> _decode(List<int> bytes, int status) {
    if (bytes.isEmpty) {
      throw StateError('听书接口返回空响应');
    }
    final payload = decodeAudioJson(utf8.decode(bytes, allowMalformed: true));
    if (payload == null) {
      throw StateError('听书接口响应无效（HTTP $status）');
    }
    final code = numOf(payload['code']);
    if (code == 101019) {
      throw StateError('这个音色暂不支持本章，换一个试试');
    }
    if (code != 0) {
      final message = strOf(payload['message']);
      throw StateError(message.isNotEmpty ? message : '听书接口错误 ${strOf(payload['code'])}');
    }
    return payload;
  }

  Future<Map<String, dynamic>> _get(String path, Map<String, String> extra) async {
    final res = await AppApi.instance.rawAppGet(path, extra: extra);
    return _decode(res.bytes, res.status);
  }

  /// playinfo 必须走「无设备参数」的 POST，原因见 AppApi.rawAppPost 的注释
  Future<Map<String, dynamic>> _post(String path, Map<String, Object?> body) async {
    final res = await AppApi.instance.rawAppPost(
      path,
      body,
      anonymous: true,
      extra: const {'aid': '1967', 'app_name': 'novelapp', 'device_platform': 'android'},
    );
    return _decode(res.bytes, res.status);
  }

  /// 本书可用的音色；列表为空说明这本书不支持听书
  Future<List<AudioTone>> tones(String bookId) async {
    if (bookId.isEmpty) return const [];
    final payload = await _get('/bookapi/audio/toneinfo/', {'book_id': bookId});
    return parseAudioTones(payload);
  }

  /// AI 朗读：一章的音频 + 段落时间轴。
  /// 时间轴拿不到也能播，所以失败时退化成空时间轴而不是整体报错。
  Future<AudioTrack> ttsTrack({
    required String bookId,
    required String chapterId,
    required String toneId,
  }) async {
    final info = await _post('/reader/audio/playinfo/', {
      'item_ids': chapterId,
      'tone_id': int.tryParse(toneId) ?? 0,
    });
    final play = parseAudioPlayInfo(info);
    if (play.url.isEmpty) throw StateError('这一章暂时没有音频');

    var points = const <AudioPoint>[];
    try {
      final tp = await _get('/reader/audio/timepoint/', {
        'book_id': bookId,
        'item_id': chapterId,
        'tone_id': toneId,
        'req_type': '1',
      });
      points = parseAudioTimepoints(tp);
    } catch (_) {
      // 时间轴只是跟读用的，缺了不影响听
    }

    return AudioTrack(
      url: play.url,
      backupUrl: play.backupUrl,
      points: points,
      isEncrypted: play.encrypted,
      key: audioKeyOf(play.keyB64),
    );
  }

  /// 真人主播：小说章节对应到有声书的哪一章，以及每段从第几毫秒开始。
  ///
  /// 主播的音频按有声书自己的章节切，和小说章节不是一一对应，
  /// 所以用 `req_type=3` 拿「小说段落 → 有声书音频」的映射，
  /// 取出现次数最多的那个音频（章节交界处偶尔有几段算到相邻音频里）。
  Future<AudioTrack> narratorTrack({
    required String bookId,
    required String chapterId,
    required String abookId,
  }) async {
    final payload = await _get('/reader/audio/timepoint/', {
      'book_id': bookId,
      'item_id': chapterId,
      'tone_id': '0',
      'req_type': '3',
    });

    final match = payload['para_match_data'];
    final rows = match is Map ? match['text_para_match_data'] : null;
    final list = rows is Map ? rows[abookId] : null;
    if (list is! List || list.isEmpty) {
      throw StateError('主播还没录到这一章，可以换 AI 音色');
    }

    final counts = <String, int>{};
    for (final r in list) {
      if (r is! Map) continue;
      final item = strOf(r['item_id']);
      if (item.isEmpty) continue;
      counts[item] = (counts[item] ?? 0) + 1;
    }
    if (counts.isEmpty) throw StateError('主播还没录到这一章，可以换 AI 音色');
    var audioId = '';
    var best = -1;
    counts.forEach((id, n) {
      if (n > best) {
        best = n;
        audioId = id;
      }
    });

    final starts = <(int, int)>[];
    for (final r in list) {
      if (r is! Map || strOf(r['item_id']) != audioId) continue;
      starts.add((numOf(r['para']).toInt(), numOf(r['start_time']).toInt()));
    }
    starts.sort((a, b) => a.$2.compareTo(b.$2));
    final points = <AudioPoint>[];
    for (var i = 0; i < starts.length; i++) {
      points.add(AudioPoint(
        para: starts[i].$1,
        start: starts[i].$2,
        end: i + 1 < starts.length ? starts[i + 1].$2 : 1 << 52,
      ));
    }

    final info = await _post('/reader/audio/playinfo/', {
      'item_ids': audioId,
      'tone_id': 0,
    });
    final play = parseAudioPlayInfo(info);
    if (play.url.isEmpty) throw StateError('这一章暂时没有音频');

    return AudioTrack(
      url: play.url,
      backupUrl: play.backupUrl,
      points: points,
      isEncrypted: play.encrypted,
      key: audioKeyOf(play.keyB64),
    );
  }

  /// 按音色类型选对应接口
  Future<AudioTrack> track({
    required String bookId,
    required String chapterId,
    required AudioTone tone,
  }) {
    return tone.isNarrator
        ? narratorTrack(bookId: bookId, chapterId: chapterId, abookId: tone.abookId)
        : ttsTrack(bookId: bookId, chapterId: chapterId, toneId: tone.toneId);
  }
}
