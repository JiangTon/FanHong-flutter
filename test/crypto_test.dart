import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:fanqie_story/data/sources/fanqie/crypto/signature.dart';
import 'package:fanqie_story/data/sources/fanqie/crypto/sm3.dart';
import 'package:fanqie_story/data/sources/fanqie/crypto/simon_speck.dart';

void main() {
  test('SM3 标准向量', () {
    final out = sm3(utf8.encode('abc'));
    expect(hexOf(out), '66c7f0f462eeedd9d1f2d46bdc10e4e24167c4875cf2f7a2297da02b8f4ba8e0');
  });

  test('签名与 Rust 参考实现逐字一致', () {
    // 期望值来自 fanqie-desktop/src-tauri/testdata/{argus,ladon}.txt
    const url =
        'https://reading.snssdk.com/reading/crypt/registerkey?iid=1&device_id=7000000000000000001&version_name=7.0.1.32&aid=1967';
    final headers = signRequestWith(
      url,
      body: utf8.encode('{"content":"abc"}'),
      nowMs: 1700000000123,
      randInt: 123456789,
      rand4: [1, 2, 3, 4],
    );
    expect(
      headers['x-argus'],
      '8oEOJVdob+G/gGROki4+AIxcKSzoGhoNl5ZSQYs+qF4aneThqFMykLJkwN4bKbaajvuRVSyq2AHwZMO4tXtcnfPG1966p4WDr9Ucur9ohiBkcgqmevSAKRCPsR79NbUR4wm86oS20JGGFqYpvx34V/MTsxco62ezfkATrwzHzAfpWFH88d9qf58LXguhDTswWJVNNFCtbYL+bLx2Py6Cn4rztMLq5RZ9hNic0R2swpKuLuIeRHT+MYYS9Ae7XYO+PKnksRTsjG94TcZ7sIZFcU14',
    );
    expect(headers['x-ladon'], 'AQIDBKM7Y7bWnOIUXmTybD6/MpGbuge4sBwUJsyHVivhtMsH');
    expect(headers['X-SS-STUB'], md5Hex(utf8.encode('{"content":"abc"}')));
    expect(headers['x-khronos'], '1700000000');
  });

  test('AES 往返', () {
    final key = List<int>.generate(16, (i) => i);
    final iv = List<int>.generate(16, (i) => 15 - i);
    const data = '番茄小说 fanqie';
    final enc = aesCbcEncrypt(key, iv, utf8.encode(data));
    expect(enc.length % 16, 0);
    expect(utf8.decode(aesCbcDecrypt(key, iv, enc)), data);
  });

  test('Speck 分组长度正确', () {
    final out = speckEncrypt(utf8.encode('0123456789abcdef0123456789abcdef'), utf8.encode('hello world!'));
    expect(out.length, 16);
  });
}
