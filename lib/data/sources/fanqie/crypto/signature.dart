/// 番茄 App 接口的请求签名（x-argus / x-ladon / X-SS-STUB）与设备注册体加密。
///
/// 算法与 fanqie-desktop 的 Rust 实现一一对应，测试向量见 test/crypto_test.dart。
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as c;

import 'simon_speck.dart';
import 'sm3.dart';

const String aid = '1967';
const String licenseId = '1611921764';
const String sdkVersion = 'v04.04.05-ov-android';
const int sdkVersionInt = 134744640;
const int callType = 738;

const List<int> signKey = [
  0xac, 0x1a, 0xda, 0xae, 0x95, 0xa7, 0xaf, 0x94, 0xa5, 0x11, 0x4a, 0xb3, 0xb3, 0xa9, 0x7d, 0xd8, //
  0x00, 0x50, 0xaa, 0x0a, 0x39, 0x31, 0x4c, 0x40, 0x52, 0x8c, 0xae, 0xc9, 0x52, 0x56, 0xc2, 0x8c,
];

const List<int> sharedKey = [172, 37, 198, 125, 221, 143, 56, 193, 179, 122, 35, 72, 130, 142, 34, 46];

const String fixedStringB64 =
    'TdTC5rgxYgkOUrPHpnM7pByyRiuCmrWKGWs521cXdST0m69/COjWjSanLjfBqVovHwWlGJKu8pSXMrYqOKrdWA==';

const List<int> _lowRand = [0xF2, 0x81];
const List<int> _highRand = [0x61, 0x6F];
const List<int> _xorPrefix = [0xF2, 0xF7, 0xFC, 0xFF, 0xF2, 0xF7, 0xFC, 0xFF];
const List<int> _argusHeader = [0xA6, 0x6E, 0xAD, 0x9F, 0x77, 0x01, 0xD0, 0x0C, 0x18];

List<int> md5Bytes(List<int> data) => c.md5.convert(data).bytes;
String md5Hex(List<int> data) => c.md5.convert(data).toString();
String sha512Hex(List<int> data) => c.sha512.convert(data).toString();
List<int> sha512Bytes(List<int> data) => c.sha512.convert(data).bytes;

String hexOf(List<int> data) =>
    data.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

List<int> unhex(String s) {
  final out = <int>[];
  for (var i = 0; i + 1 < s.length; i += 2) {
    out.add(int.parse(s.substring(i, i + 2), radix: 16));
  }
  return out;
}

String b64Encode(List<int> data) => base64.encode(data);

List<int> b64Decode(String s) => base64.decode(s.trim());

String? _queryValue(String query, String key) {
  for (final pair in query.split('&')) {
    final i = pair.indexOf('=');
    if (i < 0) continue;
    if (pair.substring(0, i) == key) return pair.substring(i + 1);
  }
  return null;
}

// ------------------------------------------------------------------ protobuf
class _Pb {
  final List<int> out = [];

  void _varintRaw(int v) {
    var x = v;
    while (x >= 0x80) {
      out.add((x & 0x7F) | 0x80);
      x >>= 7;
    }
    out.add(x & 0xFF);
  }

  void varint(int field, int v) {
    _varintRaw(field * 8);
    _varintRaw(v);
  }

  void bytes(int field, List<int> data) {
    _varintRaw(field * 8 + 2);
    _varintRaw(data.length);
    out.addAll(data);
  }

  void string(int field, String s) => bytes(field, utf8.encode(s));

  void message(int field, void Function(_Pb) build) {
    final sub = _Pb();
    build(sub);
    bytes(field, sub.out);
  }
}

String getArgus(String query, String xssStub, int timestamp, int randInt, {String appAid = aid, String appLicense = licenseId}) {
  final deviceId = _queryValue(query, 'device_id') ?? '';
  final versionName = _queryValue(query, 'version_name') ?? '';

  final bodyHash = xssStub.isEmpty
      ? sm3Prefix6(Uint8List(16))
      : sm3Prefix6(unhex(xssStub.length > 32 ? xssStub.substring(0, 32) : xssStub));
  final queryHash = query.isEmpty ? sm3Prefix6(Uint8List(16)) : sm3Prefix6(utf8.encode(query));

  final pb = _Pb()
    ..varint(1, 0x20200929 * 2)
    ..varint(2, 2)
    ..varint(3, randInt)
    ..string(4, appAid)
    ..string(5, deviceId)
    ..string(6, appLicense)
    ..string(7, versionName)
    ..string(8, sdkVersion)
    ..varint(9, sdkVersionInt)
    ..bytes(10, List<int>.filled(8, 0))
    ..varint(11, 0)
    ..varint(12, timestamp * 2)
    ..bytes(13, bodyHash)
    ..bytes(14, queryHash)
    ..message(15, (s) {
      s
        ..varint(1, 1)
        ..varint(2, 1)
        ..varint(3, 1)
        ..varint(7, 3348294860);
    })
    ..string(16, '')
    ..string(20, 'none')
    ..varint(21, callType)
    ..message(23, (s) {
      s
        ..string(1, 'NX551J')
        ..varint(2, 8196)
        ..varint(4, 2162219008);
    })
    ..varint(25, 2);

  final protobuf = <int>[...pb.out];
  final pbPad = 16 - protobuf.length % 16;
  protobuf.addAll(List<int>.filled(pbPad, pbPad));

  final seed = <int>[...signKey, ..._lowRand, ..._highRand, ...signKey];
  final digest = sm3(seed);
  final key = [
    le64(digest, 0),
    le64(digest, 8),
    le64(digest, 16),
    le64(digest, 24),
  ];

  final data = <int>[..._xorPrefix];
  for (var off = 0; off < protobuf.length; off += 16) {
    final block = simonEncryptBlock(le64(protobuf, off), le64(protobuf, off + 8), key);
    data.addAll(le64Bytes(block[0]));
    data.addAll(le64Bytes(block[1]));
  }
  for (var i = 8; i < data.length; i++) {
    data[i] ^= data[i % 8];
  }
  final reversed = data.reversed.toList();

  final plaintext = <int>[..._argusHeader, ...reversed, ..._highRand];
  final ciphertext = aesCbcEncrypt(
    md5Bytes(signKey.sublist(0, 16)),
    md5Bytes(signKey.sublist(16)),
    plaintext,
  );
  return b64Encode(<int>[..._lowRand, ...ciphertext]);
}

String getLadon(int timestamp, List<int> rand4, {String appAid = aid, String appLicense = licenseId}) {
  final plaintext = '$timestamp-$appLicense-$appAid';
  final key = md5Hex(<int>[...rand4, ...utf8.encode(appAid)]);
  final cipher = speckEncrypt(utf8.encode(key), utf8.encode(plaintext));
  return b64Encode(<int>[...rand4, ...cipher]);
}

/// 对一次请求签名；body 非空时一并参与 X-SS-STUB
Map<String, String> signRequestWith(
  String url, {
  List<int>? body,
  required int nowMs,
  required int randInt,
  required List<int> rand4,
}) {
  final uri = Uri.tryParse(url);
  final query = uri?.query ?? '';
  final xssStub = body == null ? '' : md5Hex(body);
  final ts = nowMs ~/ 1000;
  final headers = <String, String>{
    'x-argus': getArgus(query, xssStub, ts, randInt),
    'x-ladon': getLadon(ts, rand4),
    'x-khronos': '$ts',
    'x-ss-req-ticket': '$nowMs',
  };
  if (body != null) headers['X-SS-STUB'] = xssStub;
  return headers;
}

final Random _rand = Random.secure();

Map<String, String> signRequest(
  String url, {
  List<int>? body,
  String? appAid,
  String? appLicense,
}) {
  final nowMs = DateTime.now().millisecondsSinceEpoch;
  final ts = nowMs ~/ 1000;
  final uri = Uri.tryParse(url);
  final query = uri?.query ?? '';
  final xssStub = body == null ? '' : md5Hex(body);
  final rand4 = List<int>.generate(4, (_) => _rand.nextInt(256));
  final aidValue = appAid ?? aid;
  final licenseValue = appLicense ?? licenseId;
  final headers = <String, String>{
    'x-argus': getArgus(query, xssStub, ts, _rand.nextInt(0x7FFFFFFF), appAid: aidValue, appLicense: licenseValue),
    'x-ladon': getLadon(ts, rand4, appAid: aidValue, appLicense: licenseValue),
    'x-khronos': '$ts',
    'x-ss-req-ticket': '$nowMs',
  };
  if (body != null) headers['X-SS-STUB'] = xssStub;
  return headers;
}

// ------------------------------------------------------------------ TTEncrypt
/// 设备注册请求体：gzip + AES-CBC，外加 6 字节头与 32 字节随机数
List<int> ttEncrypt(List<int> data) {
  final random = List<int>.generate(32, (_) => _rand.nextInt(256));
  final seed = <int>[...sha512Bytes(random), ...b64Decode(fixedStringB64)];
  final hash = sha512Bytes(seed);
  final key = hash.sublist(0, 16);
  final iv = hash.sublist(16, 32);

  final compressed = gzip.encode(data);
  final plain = <int>[...sha512Bytes(compressed), ...compressed];
  final encrypted = aesCbcEncrypt(key, iv, plain);

  return <int>[116, 99, 5, 16, 0, 0, ...random, ...encrypted];
}
