/// 听书：音色、时间轴、一章的音频地址。
library;

import 'dart:convert';
import 'dart:typed_data';

import '../../core/jsons.dart';

/// 一个可选音色。真人主播和 AI 朗读走不同接口，所以 key 里带上类型。
class AudioTone {
  const AudioTone({
    required this.key,
    required this.kind,
    required this.title,
    this.description = '',
  });

  /// 真人主播是 `abook:<有声书 id>`，AI 朗读是纯数字 id
  final String key;

  /// `narrator` 真人主播 / `tts` AI 朗读
  final String kind;

  final String title;

  /// 官方的一句话介绍，如「自然流畅」
  final String description;

  bool get isNarrator => kind == 'narrator';

  /// 真人主播对应的有声书 id
  String get abookId => isNarrator && key.startsWith('abook:') ? key.substring(6) : '';

  /// AI 朗读的音色 id
  String get toneId => isNarrator ? '0' : key;

  String get kindLabel => isNarrator ? '真人主播' : 'AI 朗读';
}

/// 时间轴上的一句：[para] 是段评同款段落 idx，10000 表示标题；时间为毫秒
class AudioPoint {
  const AudioPoint({required this.start, required this.end, required this.para});

  final int start;
  final int end;
  final int para;

  /// 标题行在时间轴里的固定编号
  static const int titlePara = 10000;
}

/// 一章的音频：主地址 + 备用地址 + 段落时间轴 + 解密密钥
class AudioTrack {
  const AudioTrack({
    required this.url,
    this.backupUrl = '',
    this.points = const [],
    this.isEncrypted = false,
    this.key,
    this.codec = '',
  });

  final String url;
  final String backupUrl;
  final List<AudioPoint> points;

  /// 番茄的音源是 CENC 加密的 MP4，要先用 [key] 解一遍才能播
  final bool isEncrypted;

  /// 16 字节 AES-128 密钥
  final Uint8List? key;

  /// 音频编码（解密后盒子里的真实编码，如 Opus / mp4a）
  final String codec;

  bool get playable => url.isNotEmpty;
}

/// 解析番茄的听书接口。这些接口会把有声书 id 当裸数字下发（超过 2^53），
/// 直接 jsonDecode 会丢精度，所以先把 16 位以上的裸数字转成字符串。
Map<String, dynamic>? decodeAudioJson(String text) {
  if (text.trim().isEmpty) return null;
  final fixed = text.replaceAllMapped(
    RegExp(r'"(\w+)":(\d{16,})([,}\]])'),
    (m) => '"${m.group(1)}":"${m.group(2)}"${m.group(3)}',
  );
  try {
    final value = jsonDecode(fixed);
    return value is Map ? Map<String, dynamic>.from(value) : null;
  } catch (_) {
    return null;
  }
}

/// `toneinfo` 响应 → 音色列表：真人主播在前，AI 朗读按官方推荐顺序
List<AudioTone> parseAudioTones(Map<String, dynamic> payload) {
  final data = payload['data'];
  if (data is! Map) return const [];
  final out = <AudioTone>[];

  final narrators = data['audio_tones'];
  if (narrators is List) {
    for (final t in narrators) {
      if (t is! Map) continue;
      final abook = strOf(t['abook_id']);
      if (abook.isEmpty) continue;
      // 官方标题带「主播：」前缀，去掉更像人名
      var title = strOf(t['title']);
      if (title.isEmpty) title = '真人主播';
      for (final prefix in const ['主播：', '主播:']) {
        if (title.startsWith(prefix)) title = title.substring(prefix.length);
      }
      out.add(AudioTone(key: 'abook:$abook', kind: 'narrator', title: title));
    }
  }

  final tts = data['tts_tones'];
  if (tts is List) {
    for (final t in tts) {
      if (t is! Map) continue;
      final id = strOf(t['id']);
      if (id.isEmpty) continue;
      var title = strOf(t['title']);
      // 多角色音色官方只写「升级版」之类，单独看不出区别，补个说明
      if (truthy(t['is_multi_tone'])) {
        title = '${title.isEmpty ? '音色 $id' : title}（多角色）';
      } else if (title.isEmpty) {
        title = '音色 $id';
      }
      out.add(AudioTone(key: id, kind: 'tts', title: title, description: strOf(t['description'])));
    }
  }
  return out;
}

/// `timepoint?req_type=1` 响应 → AI 朗读的段落时间轴
List<AudioPoint> parseAudioTimepoints(Map<String, dynamic> payload) {
  final data = payload['data'];
  if (data is! Map) return const [];
  final list = data['time_points'];
  if (list is! List) return const [];
  final out = <AudioPoint>[];
  for (final t in list) {
    if (t is! Map) continue;
    out.add(AudioPoint(
      start: numOf(t['start_time']).toInt(),
      end: numOf(t['end_time']).toInt(),
      para: numOf(t['start_para']).toInt(),
    ));
  }
  return out;
}

/// `playinfo` 响应 → 音频地址与解密信息
({String url, String backupUrl, bool encrypted, String keyB64, String vid}) parseAudioPlayInfo(
  Map<String, dynamic> payload,
) {
  final data = payload['data'];
  final first = data is List && data.isNotEmpty ? data.first : null;
  if (first is! Map) {
    return (url: '', backupUrl: '', encrypted: false, keyB64: '', vid: '');
  }
  return (
    url: strOf(first['main_url']),
    backupUrl: strOf(first['backup_url']),
    encrypted: truthy(first['is_encrypt']),
    keyB64: strOf(first['encryption_key']),
    vid: strOf(first['vid']),
  );
}
