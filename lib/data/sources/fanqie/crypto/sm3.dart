/// SM3（GB/T 32905-2016）。番茄 App 接口的 x-argus 签名用它算 query / body 摘要。
library;

int _rotl32(int x, int n) {
  final v = x & 0xFFFFFFFF;
  if (n == 0) return v;
  return ((v << n) | (v >> (32 - n))) & 0xFFFFFFFF;
}

int _p0(int x) => (x ^ _rotl32(x, 9) ^ _rotl32(x, 17)) & 0xFFFFFFFF;
int _p1(int x) => (x ^ _rotl32(x, 15) ^ _rotl32(x, 23)) & 0xFFFFFFFF;

/// 返回 32 字节摘要
List<int> sm3(List<int> data) {
  final bitLen = data.length * 8;
  final msg = <int>[...data, 0x80];
  while (msg.length % 64 != 56) {
    msg.add(0);
  }
  // 64 位大端长度
  for (var i = 7; i >= 0; i--) {
    msg.add((bitLen >> (i * 8)) & 0xFF);
  }

  var state = <int>[
    0x7380166F,
    0x4914B2B9,
    0x172442D7,
    0xDA8A0600,
    0xA96F30BC,
    0x163138AA,
    0xE38DEE4D,
    0xB0FB0E4E,
  ];

  final w = List<int>.filled(68, 0);
  for (var offset = 0; offset < msg.length; offset += 64) {
    for (var i = 0; i < 16; i++) {
      final b = offset + i * 4;
      w[i] = (msg[b] << 24) | (msg[b + 1] << 16) | (msg[b + 2] << 8) | msg[b + 3];
    }
    for (var i = 16; i < 68; i++) {
      w[i] = (_p1(w[i - 16] ^ w[i - 9] ^ _rotl32(w[i - 3], 15)) ^
              _rotl32(w[i - 13], 7) ^
              w[i - 6]) &
          0xFFFFFFFF;
    }

    var a = state[0];
    var b = state[1];
    var c = state[2];
    var d = state[3];
    var e = state[4];
    var f = state[5];
    var g = state[6];
    var h = state[7];

    for (var i = 0; i < 64; i++) {
      final t = i <= 15 ? 0x79CC4519 : 0x7A879D8A;
      final ss1 = _rotl32((_rotl32(a, 12) + e + _rotl32(t, i % 32)) & 0xFFFFFFFF, 7);
      final ss2 = ss1 ^ _rotl32(a, 12);
      final ff = i <= 15 ? (a ^ b ^ c) : ((a & b) | (a & c) | (b & c));
      final gg = i <= 15 ? (e ^ f ^ g) : ((e & f) | ((~e) & g));
      final tt1 = (ff + d + ss2 + (w[i] ^ w[i + 4])) & 0xFFFFFFFF;
      final tt2 = gg + h + ss1 + w[i];
      d = c;
      c = _rotl32(b, 9);
      b = a;
      a = tt1;
      h = g;
      g = _rotl32(f, 19);
      f = e;
      e = _p0(tt2 & 0xFFFFFFFF);
    }

    state = [
      state[0] ^ a,
      state[1] ^ b,
      state[2] ^ c,
      state[3] ^ d,
      state[4] ^ e,
      state[5] ^ f,
      state[6] ^ g,
      state[7] ^ h,
    ].map((v) => v & 0xFFFFFFFF).toList();
  }

  final out = <int>[];
  for (final v in state) {
    out
      ..add((v >> 24) & 0xFF)
      ..add((v >> 16) & 0xFF)
      ..add((v >> 8) & 0xFF)
      ..add(v & 0xFF);
  }
  return out;
}

/// 取摘要前 6 字节，签名里当短哈希用
List<int> sm3Prefix6(List<int> data) => sm3(data).sublist(0, 6);
