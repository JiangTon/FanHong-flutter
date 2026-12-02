/// Simon / Speck 分组密码（64 位分组）与 AES-128-CBC 工具。
///
/// 番茄 App 的 x-argus 用 Simon-4-72 加密 protobuf，x-ladon 用 Speck-64；
/// 正文用 AES-128-CBC 解密。这里的位运算必须和原实现逐位一致。
library;

import 'dart:typed_data';

import 'package:pointycastle/api.dart';
import 'package:pointycastle/block/aes.dart';
import 'package:pointycastle/block/modes/cbc.dart';
import 'package:pointycastle/paddings/pkcs7.dart';
import 'package:pointycastle/padded_block_cipher/padded_block_cipher_impl.dart';

int rotl64(int x, int n) {
  if (n == 0) return x;
  return (x << n) | (x >>> (64 - n));
}

int rotr64(int x, int n) {
  if (n == 0) return x;
  return (x >>> n) | (x << (64 - n));
}

/// 小端读 8 字节
int le64(List<int> buf, int off) {
  var v = 0;
  for (var i = 7; i >= 0; i--) {
    v = (v << 8) | (buf[off + i] & 0xFF);
  }
  return v;
}

/// 小端写 8 字节
List<int> le64Bytes(int v) => List<int>.generate(8, (i) => (v >>> (i * 8)) & 0xFF);

// ------------------------------------------------------------------ Simon 4-72
const int _z4 = 0x3DC94C3A046D678B;

List<int> _simonKeyExpand(List<int> key) {
  final k = <int>[...key];
  for (var i = 4; i < 72; i++) {
    var tmp = rotr64(k[i - 1], 3);
    tmp ^= k[i - 3];
    tmp ^= rotr64(tmp, 1);
    final bit = (_z4 >> ((i - 4) % 62)) & 1;
    k.add((~k[i - 4]) ^ tmp ^ bit ^ 3);
  }
  return k;
}

List<int> simonEncryptBlock(int lo, int hi, List<int> key) {
  final k = _simonKeyExpand(key);
  var x = lo;
  var y = hi;
  for (var i = 0; i < 72; i++) {
    final tmp = y;
    final f = rotl64(y, 1) & rotl64(y, 8);
    y = x ^ f ^ rotl64(y, 2) ^ k[i];
    x = tmp;
  }
  return [x, y];
}

// ------------------------------------------------------------------ Speck-64
List<int> _speckKeySchedule(List<int> key) {
  final ks = <int>[le64(key, 0)];
  final ls = <int>[for (var i = 1; i < key.length ~/ 8; i++) le64(key, i * 8)];
  for (var x = 0; x < 33; x++) {
    final rsX = rotr64(ls[x], 8);
    final newX = x ^ (rsX + ks[x]);
    final lsY = rotl64(ks[x], 3);
    ls.add(newX);
    ks.add(newX ^ lsY);
  }
  return ks;
}

/// 与 Rust 侧一致：明文长度补到 16 的倍数后才逐块加密
List<int> speckEncrypt(List<int> key, List<int> plaintext) {
  final pad = 16 - plaintext.length % 16;
  final padded = <int>[...plaintext, ...List<int>.filled(pad, pad)];
  final ks = _speckKeySchedule(key);
  final out = <int>[];
  for (var off = 0; off < padded.length; off += 16) {
    var y = le64(padded, off);
    var x = le64(padded, off + 8);
    for (final k in ks) {
      x = k ^ (rotr64(x, 8) + y);
      y = x ^ rotl64(y, 3);
    }
    out.addAll(le64Bytes(y));
    out.addAll(le64Bytes(x));
  }
  return out;
}

// ------------------------------------------------------------------ AES-128-CBC
/// 补 PKCS7（长度恰为 16 的倍数时补满一块）
List<int> aesCbcEncrypt(List<int> key, List<int> iv, List<int> data) {
  final cipher = PaddedBlockCipherImpl(PKCS7Padding(), CBCBlockCipher(AESEngine()))
    ..init(
      true,
      PaddedBlockCipherParameters<CipherParameters?, CipherParameters?>(
        ParametersWithIV<KeyParameter>(KeyParameter(Uint8List.fromList(key)), Uint8List.fromList(iv)),
        null,
      ),
    );
  return cipher.process(Uint8List.fromList(data));
}

/// 解密后按末字节去填充；填充长度异常时保持宽松行为（不报错）
List<int> aesCbcDecrypt(List<int> key, List<int> iv, List<int> data) {
  final cipher = PaddedBlockCipherImpl(_NoPadding(), CBCBlockCipher(AESEngine()))
    ..init(
      false,
      PaddedBlockCipherParameters<CipherParameters?, CipherParameters?>(
        ParametersWithIV<KeyParameter>(KeyParameter(Uint8List.fromList(key)), Uint8List.fromList(iv)),
        null,
      ),
    );
  final out = cipher.process(Uint8List.fromList(data));
  if (out.isEmpty) return out;
  final pad = out.last;
  if (pad <= 0 || pad > out.length) return out;
  return out.sublist(0, out.length - pad);
}

/// pointycastle 的 Padding 接口实现：不补不拆，解密后由调用方按末字节裁剪
class _NoPadding implements Padding {
  @override
  String get algorithmName => 'NoPadding';

  @override
  void init([CipherParameters? params]) {}

  @override
  Uint8List process(bool pad, Uint8List data) => data;

  @override
  int addPadding(Uint8List input, int inOff) => input.length - inOff;

  @override
  int padCount(Uint8List input) => 0;
}
