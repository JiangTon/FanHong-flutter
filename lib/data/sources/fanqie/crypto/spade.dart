/// 番茄听书音频的密钥解码。
///
/// 接口下发的 `encryption_key` 是一段 base64 的「spade」字节串，
/// 解出来是 32 个十六进制字符（16 字节 AES-128 密钥）。
library;

import 'dart:convert';
import 'dart:typed_data';

/// 二进制里 1 的个数。原实现是一串位运算（靠 JS 的 32 位回绕取结果），
/// 这里直接数，避免 Dart 64 位整数下算歪。
int _bitCount(int n) {
  var v = n;
  var bits = 0;
  while (v != 0) {
    bits += v & 1;
    v >>= 1;
  }
  return bits;
}

int _base36(int c) {
  if (c >= 0x30 && c <= 0x39) return c - 0x30;
  if (c >= 0x61 && c <= 0x7A) return c - 0x61 + 10;
  return 0xFF;
}

List<int> _inner(List<int> key) {
  final out = List<int>.from(key);
  final buff = <int>[0xFA, 0x55, ...key];
  for (var i = 0; i < out.length; i++) {
    var v = (key[i] ^ buff[i]) - _bitCount(i) - 21;
    while (v < 0) {
      v += 0xFF;
    }
    out[i] = v;
  }
  return out;
}

/// spade 字节串 → 明文字符串（解不出来返回空串）
String decodeSpade(List<int> bytes) {
  if (bytes.length < 3) return '';
  final padding = (bytes[0] ^ bytes[1] ^ bytes[2]) - 0x30;
  if (padding < 0 || bytes.length < padding + 2) return '';
  final inner = bytes.sublist(1, bytes.length - padding);
  if (inner.isEmpty) return '';
  final tmp = _inner(inner);
  if (tmp.isEmpty) return '';
  final skip = _base36(tmp[0]);
  final msgLen = bytes.length - padding - 2;
  final end = 1 + msgLen - skip;
  if (end > tmp.length || end < 1) return '';
  return utf8.decode(tmp.sublist(1, end), allowMalformed: true);
}

/// `encryption_key` 字段 → 16 字节 AES 密钥；格式不认识时返回 null
Uint8List? audioKeyOf(String encryptionKey) {
  if (encryptionKey.isEmpty) return null;
  late final List<int> raw;
  try {
    raw = base64Decode(encryptionKey);
  } catch (_) {
    return null;
  }
  final hex = decodeSpade(raw).trim();
  if (hex.length != 32) return null;
  final key = Uint8List(16);
  for (var i = 0; i < 16; i++) {
    final byte = int.tryParse(hex.substring(i * 2, i * 2 + 2), radix: 16);
    if (byte == null) return null;
    key[i] = byte;
  }
  return key;
}
