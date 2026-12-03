import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fanqie_story/data/services/cenc.dart';
import 'package:pointycastle/export.dart';

/// 造一个最小的 CENC 音频文件：ftyp + moov(enca/tenc/senc/stsz/stco/stsc) + mdat。
/// 样本数据用同样的密钥和 IV 加密一遍，解出来必须和明文逐字节一致。
Uint8List buildFixture({
  required Uint8List key,
  required List<Uint8List> samples,
  required List<Uint8List> ivs,
  String codec = 'Opus',
  int ivSize = 8,
  int cryptBlock = 0,
}) {
  Uint8List u32(int v) => Uint8List.fromList([(v >> 24) & 0xFF, (v >> 16) & 0xFF, (v >> 8) & 0xFF, v & 0xFF]);

  Uint8List box(String type, List<int> payload) {
    final body = Uint8List.fromList(payload);
    return Uint8List.fromList([...u32(body.length + 8), ...type.codeUnits, ...body]);
  }

  Uint8List encrypt(Uint8List plain, Uint8List iv) {
    final full = Uint8List(16)..setRange(0, iv.length, iv);
    final cipher = CTRStreamCipher(AESEngine())..init(true, ParametersWithIV(KeyParameter(key), full));
    return cipher.process(plain);
  }

  final encrypted = <Uint8List>[];
  for (var i = 0; i < samples.length; i++) {
    encrypted.add(encrypt(samples[i], ivs[i]));
  }

  final ftyp = box('ftyp', [...'isom'.codeUnits, 0, 0, 2, 0, ...'isomiso2'.codeUnits]);

  // moov 的长度和 stco 里的偏移值无关（都是 4 字节），先占位算长度再回填
  Uint8List moovWith(int mdatOffset) {
    // version 1 才有 pattern 字节；version 0 这里是第二个 reserved
    final tenc = box('tenc', [
      cryptBlock != 0 ? 0x01 : 0x00,
      0, 0, 0, // flags
      0x00, // reserved
      cryptBlock != 0 ? (cryptBlock << 4) : 0x00,
      0x01, // isProtected
      ivSize,
      ...List.filled(16, 0x11), // default KID
    ]);
    final sinf = box('sinf', [
      ...box('frma', codec.codeUnits),
      ...box('schm', [0, 0, 0, 0, ...'cenc'.codeUnits, 0, 1, 0, 0]),
      ...box('schi', tenc),
    ]);
    // enca: 8 字节头 + 6 reserved + 2 dri + 20 音频字段 = 36，之后才是子盒子
    final enca = box('enca', [
      0, 0, 0, 0, 0, 0, // reserved
      0, 1, // data_reference_index
      0, 0, 0, 0, 0, 0, 0, 0, // version/revision/vendor
      0, 1, // channelcount
      0, 16, // samplesize
      0, 0, 0, 0, // compression id + packet size
      0x00, 0x01, 0x86, 0xA0, // samplerate 48000<<16
      ...sinf,
    ]);
    final stsd = box('stsd', [0, 0, 0, 0, ...u32(1), ...enca]);

    final sizes = <int>[...u32(0), ...u32(samples.length)];
    for (final s in samples) {
      sizes.addAll(u32(s.length));
    }
    final stsz = box('stsz', [0, 0, 0, 0, ...sizes]);

    final stco = box('stco', [0, 0, 0, 0, ...u32(1), ...u32(mdatOffset)]);
    final stsc = box('stsc', [0, 0, 0, 0, ...u32(1), ...u32(1), ...u32(samples.length), ...u32(1)]);

    final sencBody = <int>[0, 0, 0, 0, ...u32(samples.length)];
    for (final iv in ivs) {
      sencBody.addAll(iv.sublist(0, ivSize));
    }
    final senc = box('senc', sencBody);
    final saiz = box('saiz', [0, 0, 0, 0, ivSize, ...u32(samples.length)]);
    final saio = box('saio', [0, 0, 0, 0, ...u32(1), ...u32(0)]);

    final stbl = box('stbl', [...stsd, ...stsz, ...stco, ...stsc, ...senc, ...saiz, ...saio]);
    final minf = box('minf', stbl);
    final mdia = box('mdia', minf);
    final trak = box('trak', mdia);
    final mvhd = box('mvhd', List.filled(100, 0));
    return box('moov', [...mvhd, ...trak]);
  }

  final placeholder = moovWith(0);
  final mdatOffset = ftyp.length + placeholder.length + 8;
  final moov = moovWith(mdatOffset);

  final mdatBody = <int>[];
  for (final e in encrypted) {
    mdatBody.addAll(e);
  }
  final mdat = box('mdat', mdatBody);

  return Uint8List.fromList([...ftyp, ...moov, ...mdat]);
}

void main() {
  final key = Uint8List.fromList(List.generate(16, (i) => (i * 7 + 3) & 0xFF));
  final ivs = [
    Uint8List.fromList([1, 2, 3, 4, 5, 6, 7, 8]),
    Uint8List.fromList([9, 10, 11, 12, 13, 14, 15, 16]),
    Uint8List.fromList([21, 22, 23, 24, 25, 26, 27, 28]),
  ];
  final samples = [
    Uint8List.fromList(List.generate(37, (i) => (i * 13) & 0xFF)),
    Uint8List.fromList(List.generate(64, (i) => (i * 29) & 0xFF)),
    Uint8List.fromList(List.generate(19, (i) => (i * 5) & 0xFF)),
  ];

  test('解出明文，并把 encryption 盒子改名成 free', () {
    final fixture = buildFixture(key: key, samples: samples, ivs: ivs);
    final result = decryptCenc(fixture, key);

    expect(result.codec, 'Opus');
    expect(result.samples, 3);
    expect(result.scheme, 'cenc');

    // 样本数据逐字节还原
    var offset = result.data.length - (37 + 64 + 19);
    for (final s in samples) {
      expect(result.data.sublist(offset, offset + s.length), s);
      offset += s.length;
    }

    // enca / senc 都不该再出现在播放器能读到的位置
    expect(_indexOf(result.data, 'enca'.codeUnits), -1);
    expect(_indexOf(result.data, 'senc'.codeUnits), -1);
    // 样本描述被改成了真实编码
    expect(_indexOf(result.data, 'Opus'.codeUnits), greaterThan(0));
    // 文件体积不变（就地改写，偏移不动）
    expect(result.data.length, fixture.length);
  });

  test('不认识的输入抛 CencError', () {
    expect(() => decryptCenc(Uint8List.fromList(List.filled(64, 0)), key), throwsA(isA<CencError>()));
  });

  test('分段加密（crypt_byte_block 非 0）明确拒绝', () {
    final fixture = buildFixture(key: key, samples: samples, ivs: ivs, cryptBlock: 1);
    expect(() => decryptCenc(fixture, key), throwsA(isA<CencError>()));
  });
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
