/// 番茄 App 接口（reading.snssdk.com）：设备注册 → 密钥交换 → 签名请求 → 解密正文，
/// 以及搜索与段评。
///
/// 对应 fanqie-desktop 的 appapi.rs；签名与加解密细节见 crypto/。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import '../../../core/jsons.dart';
import '../../../core/net/http.dart';
import '../../../core/storage/json_store.dart';
import '../../../core/storage/paths.dart';
import '../../models/book.dart';
import 'crypto/signature.dart';
import 'crypto/simon_speck.dart';

const String appBase = 'https://reading.snssdk.com/reading';
const String commentHost = 'https://api5-normal-sinfonlinec.fqnovel.com';
const String commentBase = 'https://api5-normal-sinfonlinec.fqnovel.com/novel/commentapi';
const String appUA = 'com.dragon.read';
const String registerUrl = 'https://i.snssdk.com/service/2/device_register/?tt_data=a';

const List<(String, int)> _androidVersions = [
  ('9', 29),
  ('10', 30),
  ('11', 31),
  ('12', 32),
  ('13', 33),
  ('14', 34),
];

const List<String> _deviceModels = [
  'RMX1931', 'MI8', 'Honor10', 'P30', 'V1921A', 'Redmi Note 7', 'Redmi K20 Pro', 'MI 9', 'Mi 10 Pro', //
  'SM-G9750', 'Pixel 6', 'HD1910', 'M2011K2C', 'LIO-AN00', 'VOG-TL00', 'PCLM10', 'GM1900', 'Pixel 7 Pro',
  'Pixel 6a', 'SM-N9760', 'POCO F1',
];

const List<String> _deviceBrands = [
  'realme', 'Xiaomi', 'Huawei', 'OPPO', 'vivo', 'samsung', 'OnePlus', 'google', 'Redmi', 'HONOR', 'motorola', 'POCO',
];

/// 单次批量请求最多取多少章。接口单次上限就是 30，取满可以减少请求次数。
const int _batchSize = 30;

class _Device {
  _Device({required this.deviceId, required this.installId, this.deviceType = '', this.deviceBrand = ''});

  final String deviceId;
  final String installId;
  final String deviceType;
  final String deviceBrand;

  Map<String, dynamic> toJson() => {
        'device_id': deviceId,
        'install_id': installId,
        'device_type': deviceType,
        'device_brand': deviceBrand,
      };

  factory _Device.fromJson(Map<String, dynamic> json) => _Device(
        deviceId: strOf(json['device_id']),
        installId: strOf(json['install_id']),
        deviceType: strOf(json['device_type']),
        deviceBrand: strOf(json['device_brand']),
      );
}

class AppApi {
  AppApi._();

  static final AppApi instance = AppApi._();

  final Random _rand = Random.secure();

  _Device? _device;
  List<int>? _key;
  Object? _keyVersion;
  DateTime? _lastRequest;
  Future<void>? _warming;

  String get _deviceFile => AppPaths.instance.dataFile('device.json');

  // ------------------------------------------------------------------ 设备与密钥
  Future<void> _loadCache() async {
    final data = await JsonStore.read(_deviceFile);
    if (data is! Map) return;
    final d = _Device.fromJson(Map<String, dynamic>.from(data['device'] as Map? ?? const {}));
    if (d.deviceId.isEmpty || d.installId.isEmpty) return;
    _device = d;
    final keyHex = strOf(data['key']);
    if (keyHex.isNotEmpty) {
      try {
        _key = unhex(keyHex);
        _keyVersion = data['key_version'];
      } catch (_) {}
    }
  }

  Future<void> _saveCache() async {
    await JsonStore.write(_deviceFile, {
      'device': _device?.toJson() ?? const {},
      'key': _key == null ? '' : hexOf(_key!),
      'key_version': _keyVersion,
      'updated_at': DateTime.now().millisecondsSinceEpoch ~/ 1000,
    });
  }

  String _hex(int len) => List.generate(len, (_) => '0123456789abcdef'[_rand.nextInt(16)]).join();

  String _uuid() {
    final b = List<int>.generate(16, (_) => _rand.nextInt(256));
    b[6] = (b[6] & 0x0F) | 0x40;
    b[8] = (b[8] & 0x3F) | 0x80;
    final h = hexOf(b);
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
  }

  String _ipv6() {
    final sb = StringBuffer('fd${_hex(2)}');
    for (var i = 0; i < 7; i++) {
      sb.write(':');
      sb.write(_hex(4));
    }
    return sb.toString();
  }

  Map<String, dynamic> _buildRegisterBody() {
    final (osVersion, osApi) = _androidVersions[_rand.nextInt(_androidVersions.length)];
    final brand = _deviceBrands[_rand.nextInt(_deviceBrands.length)];
    final model = _deviceModels[_rand.nextInt(_deviceModels.length)];
    final genTime = DateTime.now().millisecondsSinceEpoch;
    final romVersion = 'coloros__${_hex(4).toUpperCase()}.'
        '${_rand.nextInt(1000000).toString().padLeft(6, '0')}.'
        '${_rand.nextInt(100000000).toString().padLeft(8, '0')} release-keys';
    return {
      'magic_tag': 'ss_app_log',
      'header': {
        'display_name': '番茄免费小说',
        'aid': 1967,
        'channel': '43536163a',
        'package': 'com.dragon.read',
        'sdk_version': '3.7.0-rc.25-fanqie-xiaoshuo',
        'sdk_target_version': 29,
        'git_hash': '711d1a7',
        'density_dpi': 240,
        'display_density': 'hdpi',
        'resolution': '720x1280',
        'language': 'zh',
        'timezone': 8,
        'access': 'wifi',
        'not_request_sender': 0,
        'carrier': 'CHINA MOBILE',
        'mcc_mnc': '46000',
        'region': 'CN',
        'tz_name': 'Asia/Shanghai',
        'tz_offset': 28800,
        'sim_region': 'cn',
        'sim_serial_number': <dynamic>[],
        'oaid_may_support': false,
        'device_platform': 'android',
        'custom': {'host_bit': 32, 'dragon_device_type': 0},
        'pre_installed_channel': '',
        'is_system_app': 0,
        'sdk_flavor': 'china',
        'guest_mode': 0,
        'os': 'Android',
        'os_version': osVersion,
        'os_api': osApi,
        'device_model': model,
        'device_brand': brand,
        'device_manufacturer': brand,
        'cpu_abi': 'arm64-v8a',
        'release_build': _hex(7),
        'cdid': _uuid(),
        'sig_hash': 'a4a27c2633195374c15651ffc3c4a497',
        'openudid': _hex(20),
        'clientudid': _uuid(),
        'req_id': _uuid(),
        'rom': _hex(14).toUpperCase(),
        'rom_version': romVersion,
        'apk_first_install_time': genTime - _rand.nextInt(365) * 86400000,
        'ipv6_list': [
          {'type': 'client_anpi', 'value': '::1'},
          {'type': 'client_anpi', 'value': _ipv6()},
          {'type': 'client_anpi', 'value': _ipv6()},
        ],
      },
      '_gen_time': genTime,
    };
  }

  /// 公共查询参数；extra 里与默认同名的键原位覆盖
  String _buildQuery(_Device device, List<MapEntry<String, String>> extra) {
    final params = <MapEntry<String, String>>[
      MapEntry('iid', device.installId),
      MapEntry('device_id', device.deviceId),
      const MapEntry('ac', 'wifi'),
      const MapEntry('channel', '43536163a'),
      const MapEntry('aid', '1967'),
      const MapEntry('app_name', 'novelapp'),
      const MapEntry('version_code', '70132'),
      const MapEntry('version_name', '7.0.1.32'),
      const MapEntry('device_platform', 'android'),
      const MapEntry('os', 'android'),
      const MapEntry('ssmix', 'a'),
      const MapEntry('os_version', '10'),
      MapEntry('device_type', device.deviceType.isEmpty ? 'P30' : device.deviceType),
      MapEntry('device_brand', device.deviceBrand.isEmpty ? 'realme' : device.deviceBrand),
      const MapEntry('update_version_code', '70132'),
      const MapEntry('manifest_version_code', '70132'),
      const MapEntry('pv_player', '70132'),
    ];
    for (final e in extra) {
      final i = params.indexWhere((p) => p.key == e.key);
      if (i >= 0) {
        params[i] = e;
      } else {
        params.add(e);
      }
    }
    return formEncode(params);
  }

  /// 设备号转 16 字节大端十六进制后按字节反转
  String _reverseHex(String deviceId) {
    final n = BigInt.tryParse(deviceId);
    if (n == null) throw HttpError('设备号不是数字：$deviceId');
    final be = n.toRadixString(16).padLeft(32, '0');
    final bytes = unhex(be);
    return hexOf(bytes.reversed.toList());
  }

  Future<_Device> _registerDevice() async {
    final body = _buildRegisterBody();
    final encrypted = ttEncrypt(utf8.encode(jsonEncode(body)));
    final res = await HttpReq.get(registerUrl)
        .withHeaders({
          'User-Agent': 'okhttp/4.10.0',
          'Content-Type': 'application/octet-stream; tt-data=a',
        })
        .post(encrypted)
        .send();
    final payload = res.json;
    if (payload is! Map || !truthy(payload['device_id_str']) || !truthy(payload['install_id_str'])) {
      throw HttpError('匿名设备注册失败：响应缺少 device_id / install_id');
    }
    final header = body['header'] as Map;
    return _Device(
      deviceId: strOf(payload['device_id_str']),
      installId: strOf(payload['install_id_str']),
      deviceType: strOf(header['device_model']),
      deviceBrand: strOf(header['device_brand']),
    );
  }

  Future<void> _registerKey() async {
    final device = _device;
    if (device == null) throw HttpError('尚未注册设备');
    final url = '$appBase/crypt/registerkey?${_buildQuery(device, const [])}';
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
    final iv = List<int>.generate(16, (_) => chars.codeUnitAt(_rand.nextInt(chars.length)));
    final data = unhex(_reverseHex(device.deviceId)).sublist(0, 8);
    final body = utf8.encode(jsonEncode({'content': b64Encode(<int>[...iv, ...aesCbcEncrypt(sharedKey, iv, data)])}));
    final res = await HttpReq.get(url)
        .withHeaders({
          ...signRequest(url, body: body),
          'User-Agent': appUA,
          'Accept': '*/*',
          'Content-Type': 'application/json; charset=utf-8',
        })
        .post(body)
        .send();
    final payload = res.json;
    final dataObj = payload is Map ? payload['data'] : null;
    if (dataObj is! Map || !truthy(dataObj['key'])) {
      throw HttpError('正文密钥注册失败：响应缺少 key');
    }
    final raw = b64Decode(strOf(dataObj['key']));
    if (raw.length < 16) throw HttpError('正文密钥注册失败：key 长度异常');
    _key = aesCbcDecrypt(sharedKey, raw.sublist(0, 16), raw.sublist(16));
    _keyVersion = dataObj['keyver'];
  }

  Future<({_Device device, List<int> key})> _ready() async {
    if (_device == null && _key == null) {
      await _loadCache();
    }
    if (_device == null) {
      _device = await _registerDevice();
    }
    if (_key == null) {
      await _registerKey();
    }
    await _saveCache();
    return (device: _device!, key: _key!);
  }

  /// 启动预热：提前注册设备和正文密钥，避免第一次读书时才等待
  Future<void> warm() {
    return _warming ??= () async {
      try {
        await _ready();
      } catch (_) {
        // 预热失败不打扰用户，第一次取正文时会重试
      } finally {
        _warming = null;
      }
    }();
  }

  Future<void> _resetKey() async {
    _key = null;
    await _registerKey();
    await _saveCache();
  }

  // ------------------------------------------------------------------ 请求

  /// 批次之间的基础间隔。
  ///
  /// 实测（同一设备、每批 30 章）：300/500ms 会大面积掉章，750ms 起单轮就能全过。
  /// 取 800ms 留余量；被限流时会自动放大，恢复后再压回来。
  /// 被限流时 [requestInterval] 会自动放大，恢复后再慢慢压回来。
  static const Duration _baseInterval = Duration(milliseconds: 800);
  static const Duration _maxInterval = Duration(seconds: 5);

  Duration _interval = _baseInterval;
  int _okStreak = 0;

  /// 当前生效的间隔。想让下载更慢/更保守，把它调大即可。
  Duration get requestInterval => _interval;
  set requestInterval(Duration value) {
    _interval = value;
    _okStreak = 0;
  }

  /// 并发请求上限。真正限制吞吐的是间隔，这里只防止短时间堆太多连接。
  int maxConcurrent = 6;

  int _active = 0;
  Future<void> _throttleTail = Future<void>.value();

  /// 一批拿到了内容：连续成功后把间隔往回收
  void _noteBatchOk() {
    _okStreak++;
    if (_okStreak >= 5 && _interval > _baseInterval) {
      final next = (_interval.inMilliseconds * 0.75).round();
      _interval = Duration(milliseconds: next < _baseInterval.inMilliseconds ? _baseInterval.inMilliseconds : next);
      _okStreak = 0;
    }
  }

  /// 一批什么都没拿到：多半是被限流，放大间隔
  void _noteBatchEmpty() {
    _okStreak = 0;
    final next = (_interval.inMilliseconds * 1.6).round();
    _interval = Duration(milliseconds: next > _maxInterval.inMilliseconds ? _maxInterval.inMilliseconds : next);
  }

  /// 串行化「按间隔放行」这段逻辑：并发时也要保证相邻两次请求不挤在一起
  Future<void> _throttle() {
    final interval = requestInterval;
    if (interval <= Duration.zero) return Future<void>.value();
    final completer = Completer<void>();
    final prev = _throttleTail;
    _throttleTail = completer.future;
    return prev.then((_) async {
      final last = _lastRequest;
      if (last != null) {
        final wait = interval - DateTime.now().difference(last);
        if (wait > Duration.zero) await Future<void>.delayed(wait);
      }
      _lastRequest = DateTime.now();
      if (!completer.isCompleted) completer.complete();
    });
  }

  /// 并发闸门：最多 [maxConcurrent] 个请求同时在飞
  Future<T> _gated<T>(Future<T> Function() action) async {
    while (_active >= maxConcurrent) {
      await Future<void>.delayed(const Duration(milliseconds: 40));
    }
    _active++;
    try {
      return await action();
    } finally {
      _active--;
    }
  }

  Future<HttpResult> _signedGet(
    String url, {
    int timeoutSec = 30,
    String? signAid,
    String? signLicense,
  }) async {
    final req = HttpReq.get(url)
      ..withHeaders({
        ...signRequest(url, appAid: signAid, appLicense: signLicense),
        'User-Agent': appUA,
        'Accept': '*/*',
      })
      ..timeout = Duration(seconds: timeoutSec)
      ..keepEncoding = false;
    return req.send();
  }

  Future<Map<String, String>> _fetchBatch(List<String> itemIds, String bookId) async {
    final ready = await _ready();
    return _gated(() => _fetchBatchInner(itemIds, bookId, ready));
  }

  Future<Map<String, String>> _fetchBatchInner(
    List<String> itemIds,
    String bookId,
    ({_Device device, List<int> key}) ready,
  ) async {
    await _throttle();
    final url = '$appBase/reader/batch_full/v?'
        '${_buildQuery(ready.device, [
      MapEntry('item_ids', itemIds.join(',')),
      MapEntry('book_id', bookId.isEmpty ? '0' : bookId),
      const MapEntry('novel_text_type', '1'),
      const MapEntry('req_type', '1'),
    ])}';
    final res = await _signedGet(url);
    _lastRequest = DateTime.now();
    if (res.status != 200) throw HttpError('章节接口返回 HTTP ${res.status}');
    if (res.bytes.isEmpty) throw HttpError('章节接口返回空响应（设备可能被作废）');
    final payload = res.json;
    final data = payload is Map ? payload['data'] : null;
    if (data is! Map || data.isEmpty) throw HttpError('章节接口返回空响应（设备可能被作废）');

    final out = <String, String>{};
    var invalid = 0;
    for (final entry in data.entries) {
      final item = entry.value;
      if (item is! Map) continue;
      final content = strOf(item['content']);
      if (content.isEmpty || content == 'Invalid') {
        if (content == 'Invalid') invalid++;
        continue;
      }
      List<int> raw;
      try {
        raw = b64Decode(content);
      } catch (_) {
        continue;
      }
      if (raw.length < 16) continue;
      var plain = aesCbcDecrypt(ready.key, raw.sublist(0, 16), raw.sublist(16));
      if (item['compress_status'] == 1) {
        try {
          plain = gzip.decode(plain);
        } catch (_) {
          // 密钥过期时服务端照常返回，只是解出来是乱码：按密钥失效处理
          invalid++;
          continue;
        }
      }
      try {
        out['${entry.key}'] = utf8.decode(plain);
      } catch (_) {
        invalid++;
      }
    }
    if (out.isEmpty && invalid > 0) throw HttpError('正文密钥失效，需要重新注册');
    return out;
  }

  /// 批量取章节正文 xhtml：{ 章节 id → xhtml }，拿不到的章节不在结果里
  /// 批量取正文。
  ///
  /// 批次按 [concurrency] 个窗口提交，默认 1（串行）。
  ///
  /// 实测：同一设备同时飞 2 个批次、间隔 700ms 就会掉章，所以提速靠的是
  /// 「把间隔从 6 秒压到 0.7 秒」而不是并发。真的要多路并发，得配多台设备。
  /// 拿不到的章节进入下一轮补取，退避时间随轮次递增。
  Future<Map<String, String>> fetchChapters(
    List<String> itemIds,
    String bookId, {
    int maxRounds = 3,
    int concurrency = 1,
  }) async {
    final pending = itemIds.where((s) => s.isNotEmpty).toList();
    final result = <String, String>{};
    if (pending.isEmpty) return result;

    var queue = pending;
    for (var round = 0; round < maxRounds; round++) {
      if (queue.isEmpty) break;
      if (round > 0) {
        // 上一轮有缺口才等：第 1 轮补取等 3 秒，第 2 轮等 6 秒
        await Future<void>.delayed(Duration(seconds: 3 + round * 3));
      }

      final batches = <List<String>>[];
      for (var n = 0; n * _batchSize < queue.length; n++) {
        batches.add(queue.skip(n * _batchSize).take(_batchSize).toList());
      }

      for (var i = 0; i < batches.length; i += concurrency) {
        final window = batches.skip(i).take(concurrency).toList();
        final got = await Future.wait(window.map((b) => _fetchBatchSafe(b, bookId)));
        for (final chunk in got) {
          result.addAll(chunk);
        }
      }

      queue = queue.where((id) => !result.containsKey(id)).toList();
    }
    return result;
  }

  /// 单批 + 自愈。并发时多个批次可能同时撞上「设备失效」，用锁保证只恢复一次。
  Future<Map<String, String>> _fetchBatchSafe(List<String> batch, String bookId) async {
    try {
      final got = await _fetchBatch(batch, bookId);
      if (got.isEmpty) {
        _noteBatchEmpty();
      } else {
        _noteBatchOk();
      }
      return got;
    } on HttpError catch (e) {
      final message = e.message;
      if (message.contains('空响应')) {
        await _recoverDevice();
        return _fetchBatch(batch, bookId);
      }
      if (message.contains('密钥失效')) {
        await _recoverKey();
        return _fetchBatch(batch, bookId);
      }
      // 网络抖动之类的：这一批记为未取到，交给下一轮
      _noteBatchEmpty();
      return const {};
    }
  }

  Future<void>? _recoveringDevice;
  Future<void>? _recoveringKey;

  Future<void> _recoverDevice() => _recoveringDevice ??= () async {
        try {
          await Future<void>.delayed(const Duration(seconds: 2));
          _device = await _registerDevice();
          _key = null;
          await _registerKey();
          await _saveCache();
        } finally {
          _recoveringDevice = null;
        }
      }();

  Future<void> _recoverKey() => _recoveringKey ??= () async {
        try {
          await _resetKey();
        } finally {
          _recoveringKey = null;
        }
      }();

  /// 网页站同源挂载的 App 接口：部分接口只在 fanqienovel.com/reading 下提供
  /// （fanqie-assistant 的搜索 tab 就是这么调的）
  Future<dynamic> getWebJson(String path, {Map<String, String> extra = const {}, String cookie = ''}) async {
    final ready = await _ready();
    final url = 'https://fanqienovel.com/reading$path?${_buildQuery(ready.device, extra.entries.toList())}';
    final headers = <String, String>{
      ...signRequest(url),
      'User-Agent': 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 '
          '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
      'Accept': 'application/json, text/plain, */*',
      'Referer': 'https://fanqienovel.com/',
    };
    if (cookie.isNotEmpty) headers['Cookie'] = cookie;
    final res = await HttpReq.get(url).withHeaders(headers).send();
    if (res.bytes.isEmpty) throw HttpError('$path 返回空响应（设备可能被作废）');
    final payload = res.json;
    if (payload is! Map) throw HttpError('$path 响应不是 JSON（HTTP ${res.status}）');
    final code = numOf(payload['code']);
    if (code != 0) {
      throw HttpError(truthy(payload['message']) ? strOf(payload['message']) : '$path 错误 $code');
    }
    return payload;
  }

  /// 走 App 网关的原始请求：返回完整响应，不解析。
  /// 给新接口探测/扩展用，短剧这类接口的响应类型不固定。
  Future<HttpResult> rawAppGet(
    String path, {
    Map<String, String> extra = const {},
    String base = appBase,
    String? signAid,
    String? signLicense,
  }) async {
    final ready = await _ready();
    final url = '$base$path?${_buildQuery(ready.device, extra.entries.toList())}';
    return _signedGet(url, signAid: signAid, signLicense: signLicense);
  }

  /// 走 App 网关的签名 POST：听书这类接口只认 POST + JSON 体，
  /// 用 GET 打会返回 200 加空响应，很容易误判成「设备失效」。
  ///
  /// [anonymous] 为 true 时**不带设备参数**。听书的 playinfo 就是这样：
  /// 一旦请求里出现 `iid` / `device_id`，服务端会返回 200 加空响应体，
  /// 只留 `aid` / `app_name` / `device_platform` 才给数据（已实测）。
  Future<HttpResult> rawAppPost(
    String path,
    Object body, {
    Map<String, String> extra = const {},
    String base = appBase,
    bool anonymous = false,
    String? signAid,
    String? signLicense,
  }) async {
    final ready = await _ready();
    final query = anonymous
        ? extra.entries.map((e) => '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}').join('&')
        : _buildQuery(ready.device, extra.entries.toList());
    final url = '$base$path?$query';
    final bytes = utf8.encode(jsonEncode(body));
    return HttpReq.get(url)
        .withHeaders({
          ...signRequest(url, body: bytes, appAid: signAid, appLicense: signLicense),
          'User-Agent': appUA,
          'Accept': '*/*',
          'Content-Type': 'application/json; charset=utf-8',
        })
        .post(bytes)
        .send();
  }

  /// 走同源挂载口的原始请求
  Future<HttpResult> rawWebGet(String path, {Map<String, String> extra = const {}}) async {
    final ready = await _ready();
    final url = 'https://fanqienovel.com/reading$path?${_buildQuery(ready.device, extra.entries.toList())}';
    return HttpReq.get(url)
        .withHeaders({
          ...signRequest(url),
          'User-Agent': 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 '
              '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
          'Accept': 'application/json, text/plain, */*',
          'Referer': 'https://fanqienovel.com/',
          'Cookie': 'novel_web_id=1234567890123',
        })
        .send();
  }

  /// 通用签名 GET：给新增接口留的口子（搜索 tab、书城 cell 等）
  Future<dynamic> getJson(String path, {Map<String, String> extra = const {}}) async {
    final ready = await _ready();
    final url = '$appBase$path?${_buildQuery(ready.device, extra.entries.toList())}';
    final res = await _signedGet(url);
    if (res.bytes.isEmpty) throw HttpError('$path 返回空响应（设备可能被作废）');
    final payload = res.json;
    if (payload is! Map) throw HttpError('$path 响应不是 JSON');
    final code = numOf(payload['code']);
    if (code != 0) {
      throw HttpError(truthy(payload['message']) ? strOf(payload['message']) : '$path 错误 $code');
    }
    return payload;
  }

  // ------------------------------------------------------------------ 搜索
  Future<List<Book>> searchBooks(String query, {int offset = 0, int count = 20}) async {
    final ready = await _ready();
    final url = '$appBase/bookapi/search/page/v/?'
        '${_buildQuery(ready.device, [
      MapEntry('query', query),
      MapEntry('offset', '$offset'),
      MapEntry('count', '$count'),
    ])}';
    final res = await _signedGet(url);
    if (res.status != 200 || res.bytes.isEmpty) throw HttpError('搜索接口返回 HTTP ${res.status}');
    final payload = res.json;
    if (payload is! Map) throw HttpError('搜索接口响应无效');
    if (numOf(payload['code']) != 0) throw HttpError('搜索接口错误：${strOf(payload['message'])}');
    final data = payload['data'];
    final out = <Book>[];
    if (data is List) {
      for (final cell in data) {
        final books = cell is Map ? cell['book_data'] : null;
        if (books is! List || books.isEmpty) continue;
        final b = books.first;
        if (b is! Map || !truthy(b['book_id']) || strOf(b['book_type']) == '1') continue;
        out.add(Book(
          id: strOf(b['book_id']),
          title: strOf(b['book_name']),
          author: strOf(b['author']),
          cover: strOf(b['thumb_url']),
          description: strOf(b['abstract']),
          category: strOf(b['category']),
          wordCount: numOf(b['word_number']).toInt(),
          status: strOf(b['creation_status']) == '0' ? '已完结' : '连载中',
          latestChapter: strOf(b['last_chapter_title']),
        ));
      }
    }
    return out;
  }

  /// 搜索落地页：番茄热搜榜的热词（plan/v 的 472 号 cell）。
  /// 只取热词，短剧/漫画那些榜单这里用不上。
  Future<List<String>> hotSearchWords() async {
    final payload = await getJson('/bookapi/plan/v', extra: {
      'search_source': '1',
      'scene': '10',
      'new_search_middle_page': 'true',
      'search_middle_page_version': '2',
      'from': 'search_input_page',
      'tab_name': 'store',
      'bookstore_tab': '2',
      'bookstore_tab_type': '2',
      'hot_word_exchange': 'false',
      'query_history_removed': 'false',
      'user_is_login': '0',
    });
    final out = <String>[];
    void takeWords(Object? cell) {
      final tags = cell is Map ? cell['search_tag_data'] : null;
      if (tags is! List) return;
      for (final t in tags) {
        if (t is! Map) continue;
        final word = strOf(t['tag_title']);
        if (word.isNotEmpty && !out.contains(word)) out.add(word);
      }
    }

    final cells = payload['data'];
    if (cells is List) {
      for (final cell in cells) {
        takeWords(cell);
        final subs = cell is Map ? cell['cell_data'] : null;
        if (subs is List) {
          for (final sub in subs) {
            // 472 = 番茄热搜榜
            if (sub is Map && numOf(sub['show_type']) == 472) takeWords(sub);
          }
        }
      }
    }
    return out.take(20).toList();
  }

  // ------------------------------------------------------------------ 段评
  Future<dynamic> _commentCall(String path, {Map<String, dynamic>? body, bool write = false, String host = commentBase, String cookie = ''}) async {
    final ready = await _ready();
    if (write && cookie.isEmpty) throw HttpError('请先登录番茄账号');
    final url = '$host$path?${_buildQuery(ready.device, const [MapEntry('compliance_status', '0')])}';
    final bytes = body == null ? null : utf8.encode(jsonEncode(body));
    final headers = <String, String>{
      ...signRequest(url, body: write ? bytes : null),
      'User-Agent': appUA,
      'Accept': '*/*',
    };
    if (cookie.isNotEmpty) headers['Cookie'] = cookie;
    final req = HttpReq.get(url).withHeaders(headers);
    if (bytes != null) {
      req.withHeaders({'Content-Type': 'application/json; charset=utf-8'});
      req.post(bytes);
    }
    req.timeout = const Duration(seconds: 15);
    final res = await req.send();
    if (res.bytes.isEmpty) throw HttpError('评论接口返回空响应');
    final payload = res.json;
    if (payload is! Map) throw HttpError('评论接口响应无效');
    final code = numOf(payload['code']);
    if (code == 103006) throw HttpError('番茄登录已失效，请重新登录');
    if (code != 0) {
      throw HttpError(truthy(payload['message']) ? strOf(payload['message']) : '评论接口错误 ${strOf(payload['code'])}');
    }
    return truthy(payload['data']) ? payload['data'] : <String, dynamic>{};
  }

  /// { 段落 idx: 评论数 }
  Future<Map<String, int>> commentStats(String itemId, {String cookie = ''}) async {
    final data = await _commentCall('/idea/list/$itemId/v1/', cookie: cookie);
    final out = <String, int>{};
    final inner = data is Map ? data['data'] : null;
    if (inner is Map) {
      inner.forEach((k, v) {
        final n = numOf(v is Map ? v['count'] : v).toInt();
        if (n > 0) out['$k'] = n;
      });
    }
    return out;
  }

  Future<({List<Map<String, dynamic>> comments, String cursor, bool hasMore})> commentList({
    required String itemId,
    required String bookId,
    required int paraIndex,
    String cursor = '',
    int sort = 1,
    String cookie = '',
  }) async {
    final data = await _commentCall(
      '/comment/list/$itemId/v1/',
      body: {
        'chapter_id': itemId,
        'comment_source': 2,
        'comment_type': 1,
        'group_type': 15,
        'count': 20,
        'sort': sort,
        'cursor': cursor,
        'business_param': {'book_id': bookId, 'item_version': '0', 'para_index': paraIndex},
      },
      cookie: cookie,
    );
    final info = data is Map ? data['common_list_info'] : null;
    final list = data is Map ? data['data_list'] : null;
    final comments = <Map<String, dynamic>>[];
    if (list is List) {
      for (final x in list) {
        final c = x is Map ? x['comment'] : null;
        if (c is Map && truthy(c)) comments.add(_flattenComment(c, false));
      }
    }
    return (
      comments: comments,
      cursor: strOf(info is Map ? info['cursor'] : ''),
      hasMore: truthy(info is Map ? info['has_more'] : false),
    );
  }

  Future<({List<Map<String, dynamic>> replies, String cursor, bool hasMore})> commentReplies({
    required String commentId,
    String cursor = '',
    String cookie = '',
  }) async {
    final data = await _commentCall(
      '/reply/list/$commentId/v1/',
      body: {
        'comment_id': commentId,
        'comment_source': 5,
        'comment_type': 1,
        'group_type': 15,
        'count': 20,
        'cursor': cursor,
      },
      cookie: cookie,
    );
    final info = data is Map ? data['common_list_info'] : null;
    final list = data is Map ? data['reply_list'] : null;
    final replies = <Map<String, dynamic>>[];
    if (list is List) {
      for (final r in list) {
        if (r is Map) replies.add(_flattenComment(r, true));
      }
    }
    return (
      replies: replies,
      cursor: truthy(info is Map ? info['cursor'] : '') ? strOf(info['cursor']) : strOf(data is Map ? data['cursor'] : ''),
      hasMore: truthy(info is Map && info['has_more'] != null ? info['has_more'] : (data is Map ? data['has_more'] : false)),
    );
  }

  String _https(Object? u) {
    final s = strOf(u);
    return s.startsWith('http://') ? 'https://${s.substring(7)}' : s;
  }

  List<Map<String, dynamic>> _commentImages(Map content) {
    final list = content['image_data_list']?['image_data'];
    final out = <Map<String, dynamic>>[];
    if (list is! List) return out;
    for (final im in list) {
      if (im is! Map) continue;
      final url = _https(or([im['dynamic_url'], im['web_url'], im['web_uri']]));
      final thumbSrc = _https(or([im['dynamic_url'], im['web_uri']]));
      if (url.isEmpty) continue;
      out.add({
        'thumb': thumbSrc.isEmpty ? url : thumbSrc,
        'url': url,
        'width': numOf(im['width']).toInt(),
        'height': numOf(im['height']).toInt(),
      });
    }
    return out;
  }

  Map<String, dynamic> _flattenComment(Map c, bool isReply) {
    final cm = truthy(c['common']) ? c['common'] : (c['Common'] ?? const {});
    final user = cm['user_info'] ?? const {};
    final base = user['base_info'] ?? const {};
    final tag = user['user_tag'] ?? const {};
    final stat = truthy(c['stat']) ? c['stat'] : (c['Stat'] ?? const {});
    final replyTo = c['reply_to_user_info']?['base_info'] ?? const {};
    var ownId = isReply ? or([c['reply_id'], c['comment_id']]) : c['comment_id'];
    if (!truthy(ownId)) ownId = c['comment_id'];
    final titles = <String>[];
    final titleInfo = tag['user_title_info'];
    if (titleInfo is List) {
      for (final t in titleInfo) {
        if (t is Map && truthy(t['zh_title'])) titles.add(strOf(t['zh_title']));
      }
    }
    final serviceId = numOf(cm['service_id']);
    return {
      'id': strOf(ownId),
      'isReply': isReply,
      'userId': strOf(or([user['user_id'], base['user_id']])),
      'serviceId': serviceId == 0 ? 1 : serviceId.toInt(),
      'liked': truthy(c['user_action']?['user_digg']),
      'text': strOf(cm['content']?['text']),
      'images': _commentImages(cm['content'] ?? const {}),
      'time': numOf(c['create_timestamp']).toInt(),
      'userName': truthy(base['user_name']) ? strOf(base['user_name']) : '番茄用户',
      'avatar': _https(base['user_avatar']),
      'isAuthor': truthy(tag['is_author']),
      'isVip': truthy(tag['is_vip']),
      'titles': titles,
      'diggCount': numOf(stat['digg_count']).toInt(),
      'replyCount': numOf(stat['reply_count']).toInt(),
      'authorLiked': truthy(c['user_action']?['author']),
      'replyTo': strOf(replyTo['user_name']),
    };
  }
}
