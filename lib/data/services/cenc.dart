/// 番茄听书音频的解密。
///
/// 接口下发的音源是 **CENC 加密的 MP4**（`enca` 样本描述 + `senc` 每样本 IV +
/// `tenc` 密钥标识），密钥由 `playinfo` 的 `encryption_key` 给出。
/// 系统播放器不认识 `enca`，所以下载后要把样本数据用 AES-CTR 解回来，
/// 并把几个加密相关的盒子改名成 `free`（保持体积不变、偏移不动）。
///
/// 只处理「整样本加密、无子样本」这种音频常见情况；遇到看不懂的结构会抛异常，
/// 调用方据此降级，不会把半解密的数据交给播放器。
library;

import 'dart:typed_data';

import 'package:pointycastle/export.dart';

class CencError implements Exception {
  CencError(this.message);
  final String message;
  @override
  String toString() => message;
}

class _Box {
  _Box(this.type, this.start, this.size, this.header);

  final String type;
  final int start;
  final int size;
  final int header;

  int get end => start + size;
  int get body => start + header;
}

List<_Box> _children(Uint8List d, int from, int to) {
  final out = <_Box>[];
  var i = from;
  while (i + 8 <= to) {
    var size = _u32(d, i);
    final type = String.fromCharCodes(d.sublist(i + 4, i + 8));
    var header = 8;
    if (size == 1) {
      if (i + 16 > to) break;
      size = _u64(d, i + 8);
      header = 16;
    } else if (size == 0) {
      size = to - i;
    }
    if (size < header || i + size > to) break;
    out.add(_Box(type, i, size, header));
    i += size;
  }
  return out;
}

_Box? _find(Uint8List d, int from, int to, String type) {
  for (final b in _children(d, from, to)) {
    if (b.type == type) return b;
  }
  return null;
}

_Box? _path(Uint8List d, List<String> types) {
  _Box? cur;
  var from = 0;
  var to = d.length;
  for (final t in types) {
    cur = _find(d, from, to, t);
    if (cur == null) return null;
    from = cur.body;
    to = cur.end;
  }
  return cur;
}

int _u32(Uint8List d, int i) =>
    (d[i] << 24) | (d[i + 1] << 16) | (d[i + 2] << 8) | d[i + 3];

int _u64(Uint8List d, int i) => (_u32(d, i) << 32) | _u32(d, i + 4);

/// 解密结果：就地改写的字节 + 一些便于排查的信息
class CencResult {
  CencResult({
    required this.data,
    required this.codec,
    required this.samples,
    required this.scheme,
  });

  final Uint8List data;

  /// 真实编码（`frma` 里写的，如 `Opus` / `mp4a`）
  final String codec;
  final int samples;
  final String scheme;
}

/// 把 CENC 加密的 MP4 解成普通 MP4。不认识的结构抛 [CencError]。
CencResult decryptCenc(Uint8List input, Uint8List key) {
  final d = Uint8List.fromList(input);

  final moov = _find(d, 0, d.length, 'moov');
  if (moov == null) throw CencError('音频文件缺少 moov，可能没下载完整');
  final trak = _find(d, moov.body, moov.end, 'trak');
  if (trak == null) throw CencError('音频文件缺少音轨');
  final stbl = _path(d, ['moov', 'trak', 'mdia', 'minf', 'stbl']);
  if (stbl == null) throw CencError('音频文件缺少 stbl');

  final stsd = _find(d, stbl.body, stbl.end, 'stsd');
  final stsz = _find(d, stbl.body, stbl.end, 'stsz');
  final stco = _find(d, stbl.body, stbl.end, 'stco') ?? _find(d, stbl.body, stbl.end, 'co64');
  final stsc = _find(d, stbl.body, stbl.end, 'stsc');
  final senc = _find(d, stbl.body, stbl.end, 'senc');
  if (stsd == null || stsz == null || stco == null || stsc == null) {
    throw CencError('音频文件的样本表不完整');
  }

  // ---------- 样本描述（stsd）：拿到真实编码与要改名的盒子 ----------
  final entries = _children(d, stsd.body + 8, stsd.end);
  final entry = entries.isEmpty ? null : entries.first;
  if (entry == null) throw CencError('音频文件没有样本描述');
  final isEncrypted = entry.type == 'enca' || entry.type == 'encv';
  var codec = entry.type;
  var scheme = '';
  if (isEncrypted) {
    final sinf = _find(d, entry.body + 28, entry.end, 'sinf');
    if (sinf != null) {
      final frma = _find(d, sinf.body, sinf.end, 'frma');
      if (frma != null && frma.end - frma.body >= 4) {
        codec = String.fromCharCodes(d.sublist(frma.body, frma.body + 4));
      }
      final schm = _find(d, sinf.body, sinf.end, 'schm');
      if (schm != null && schm.end - schm.body >= 8) {
        scheme = String.fromCharCodes(d.sublist(schm.body + 4, schm.body + 8));
      }
      // 播放器不该看到 sinf：改名成 free，体积不变
      _rename(d, sinf, 'free');
    }
    _rename(d, entry, codec);
  }

  // ---------- tenc：是否受保护、IV 长度、加密块模式 ----------
  var protected = true;
  var ivSize = 8;
  var cryptBlock = 0;
  var skipBlock = 0;
  // tenc 在 sinf/schi 里；sinf 刚才已被改名成 free，这里按类型找回来
  final sinfBox = _find(d, entry.body + 28, entry.end, 'free');
  if (sinfBox != null) {
    final schi = _find(d, sinfBox.body, sinfBox.end, 'schi');
    final t = schi == null ? null : _find(d, schi.body, schi.end, 'tenc');
    if (t != null) {
      // tenc 布局（ISO 23001-7）：
      //   version 0：reserved(1) reserved(1) isProtected(1) ivSize(1) KID(16)
      //   version 1：reserved(1) pattern(1)   isProtected(1) ivSize(1) KID(16)
      final version = d[t.body];
      var p = t.body + 4;
      if (version != 0) {
        cryptBlock = d[p + 1] >> 4;
        skipBlock = d[p + 1] & 0x0F;
      }
      p += 2;
      protected = d[p] != 0;
      ivSize = d[p + 1] & 0xFF;
    }
  }
  if (!isEncrypted || !protected) {
    // 只是标了 is_encrypt，其实没加密：原样返回
    return CencResult(data: d, codec: codec, samples: 0, scheme: scheme);
  }
  if (cryptBlock != 0 || skipBlock != 0) {
    throw CencError('这一章的音频用了分段加密，暂不支持解密');
  }

  // ---------- 样本大小 / 块偏移 / 块内样本数 ----------
  final sizes = <int>[];
  final uniform = _u32(d, stsz.body + 4);
  final sampleCount = _u32(d, stsz.body + 8);
  if (uniform != 0) {
    for (var i = 0; i < sampleCount; i++) {
      sizes.add(uniform);
    }
  } else {
    for (var i = 0; i < sampleCount; i++) {
      sizes.add(_u32(d, stsz.body + 12 + i * 4));
    }
  }

  final chunkCount = _u32(d, stco.body + 4);
  final wide = stco.type == 'co64';
  final chunks = <int>[];
  for (var i = 0; i < chunkCount; i++) {
    chunks.add(wide ? _u64(d, stco.body + 8 + i * 8) : _u32(d, stco.body + 8 + i * 4));
  }

  final stscCount = _u32(d, stsc.body + 4);
  final runs = <(int, int)>[];
  for (var i = 0; i < stscCount; i++) {
    final p = stsc.body + 8 + i * 12;
    runs.add((_u32(d, p), _u32(d, p + 4)));
  }
  if (runs.isEmpty) throw CencError('音频文件缺少样本分块表');

  // ---------- senc：每样本 IV ----------
  if (senc == null) throw CencError('音频文件缺少加密信息（senc）');
  final sencFlags = ((d[senc.body + 1] & 0xFF) << 16) | ((d[senc.body + 2] & 0xFF) << 8) | (d[senc.body + 3] & 0xFF);
  final sencCount = _u32(d, senc.body + 4);
  final hasSubsamples = (sencFlags & 0x2) != 0;
  if (hasSubsamples) {
    throw CencError('这一章的音频按子样本加密，暂不支持解密');
  }
  var ivLen = ivSize == 0 ? 16 : ivSize;
  final infoSize = _saizInfoSize(d, stbl);
  if (ivSize == 0 && infoSize > 0) ivLen = infoSize;

  final ivs = <Uint8List>[];
  var p = senc.body + 8;
  for (var i = 0; i < sencCount; i++) {
    if (p + ivLen > senc.end) throw CencError('加密信息不完整');
    final iv = Uint8List(16);
    iv.setRange(0, ivLen, d.sublist(p, p + ivLen));
    ivs.add(iv);
    p += ivLen;
  }

  // senc / saiz / saio 指向的辅助数据已无用，改名成 free
  _rename(d, senc, 'free');
  for (final t in ['saiz', 'saio']) {
    final b = _find(d, stbl.body, stbl.end, t);
    if (b != null) _rename(d, b, 'free');
  }

  // ---------- 逐样本解密（AES-CTR，就地覆盖） ----------
  var sample = 0;
  var decrypted = 0;
  for (var c = 0; c < chunks.length; c++) {
    var perChunk = 0;
    for (final r in runs) {
      if (r.$1 <= c + 1) perChunk = r.$2;
    }
    var offset = chunks[c];
    for (var k = 0; k < perChunk && sample < sizes.length; k++) {
      final size = sizes[sample];
      if (offset + size > d.length) throw CencError('音频数据被截断');
      if (sample < ivs.length && size > 0) {
        final cipher = CTRStreamCipher(AESEngine())
          ..init(false, ParametersWithIV(KeyParameter(key), ivs[sample]));
        final plain = cipher.process(Uint8List.fromList(d.sublist(offset, offset + size)));
        d.setRange(offset, offset + size, plain);
        decrypted++;
      }
      offset += size;
      sample++;
    }
  }

  return CencResult(data: d, codec: codec, samples: decrypted, scheme: scheme);
}

int _saizInfoSize(Uint8List d, _Box stbl) {
  final saiz = _find(d, stbl.body, stbl.end, 'saiz');
  if (saiz == null) return 0;
  return d[saiz.body + 4] & 0xFF;
}

void _rename(Uint8List d, _Box box, String type) {
  if (type.length != 4) return;
  d[box.start + 4] = type.codeUnitAt(0);
  d[box.start + 5] = type.codeUnitAt(1);
  d[box.start + 6] = type.codeUnitAt(2);
  d[box.start + 7] = type.codeUnitAt(3);
}
