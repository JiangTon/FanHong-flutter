/// 极简 HTTP 客户端：直接基于 dart:io，避免额外依赖，也方便控制重定向与编码。
library;

import 'dart:convert';
import 'dart:io';

class HttpResult {
  HttpResult(this.status, this.headers, this.bytes);

  final int status;
  final Map<String, String> headers;
  final List<int> bytes;

  String get text => utf8.decode(bytes, allowMalformed: true);

  dynamic get json {
    try {
      return jsonDecode(text);
    } catch (_) {
      return null;
    }
  }
}

class HttpError implements Exception {
  HttpError(this.message);
  final String message;
  @override
  String toString() => message;
}

class HttpReq {
  HttpReq(this.url);

  factory HttpReq.get(String url) => HttpReq(url);

  final String url;
  String method = 'GET';
  final Map<String, String> headers = {};
  List<int>? body;
  Duration timeout = const Duration(seconds: 30);
  bool follow = true;
  bool keepEncoding = true;

  HttpReq post(List<int> data) {
    method = 'POST';
    body = data;
    return this;
  }

  HttpReq withHeaders(Map<String, String> values) {
    headers.addAll(values);
    return this;
  }

  /// 是否走系统代理。默认 false（直连）。
  ///
  /// Windows 上系统/环境里常挂着一个本地代理（如 127.0.0.1:xxxx），
  /// dart:io 的 HttpClient 默认会读它，导致所有书源/短剧请求卡在骨架屏。
  /// 本项目的接口都是公网直连，默认绕开代理；真需要时代用方显式置 true。
  bool useProxy = false;

  Future<HttpResult> send() async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15)
      ..idleTimeout = const Duration(seconds: 10)
      ..autoUncompress = true
      ..findProxy = useProxy ? HttpClient.findProxyFromEnvironment : (uri) => 'DIRECT';
    try {
      final uri = Uri.parse(url);
      final req = await client.openUrl(method, uri).timeout(timeout);
      req.followRedirects = follow;
      if (!keepEncoding) req.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
      headers.forEach((k, v) => req.headers.set(k, v));
      if (body != null) req.add(body!);
      final res = await req.close().timeout(timeout);
      final bytes = await res
          .fold<List<int>>(<int>[], (acc, chunk) => acc..addAll(chunk))
          .timeout(timeout);
      final map = <String, String>{};
      res.headers.forEach((name, values) {
        map[name.toLowerCase()] = values.join(',');
      });
      return HttpResult(res.statusCode, map, bytes);
    } on SocketException catch (e) {
      throw HttpError('网络不可用：${e.message}');
    } on HttpException catch (e) {
      throw HttpError('请求失败：${e.message}');
    } finally {
      client.close(force: true);
    }
  }
}

/// 对应 JS 的 encodeURI：保留 URL 保留字符，其余转 %XX
String encodeUri(String path) {
  final out = StringBuffer();
  for (final b in utf8.encode(path)) {
    final keep = (b >= 0x30 && b <= 0x39) ||
        (b >= 0x41 && b <= 0x5A) ||
        (b >= 0x61 && b <= 0x7A) ||
        "-_.!~*'();/?:@&=+\$,#[]%".codeUnits.contains(b);
    if (keep) {
      out.writeCharCode(b);
    } else {
      out.write('%${b.toRadixString(16).toUpperCase().padLeft(2, '0')}');
    }
  }
  return out.toString();
}

/// 对应 JS 的 URLSearchParams.toString()
String formEncode(List<MapEntry<String, String>> pairs) =>
    pairs.map((e) => '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}').join('&');
