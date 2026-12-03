/// 红果数据通道：走本机 hongguo-web 服务（http://127.0.0.1:8787）。
///
/// 为什么不直连官网：直连在部分 Windows 环境会被本地代理/网络策略挂住，
/// 页面永远停在骨架屏。hongguo-web 是 Node 服务端，签名取址、CENC 解密、
/// 转码都在它那边完成，Flutter 只需访问本机 HTTP，稳定且无需签名。
///
/// 服务未启动时会给出明确提示（`请先启动 hongguo-web 服务`），
/// 页面显示错误 + 重试，而不是无限骨架屏。
///
/// 接口见 hongguo-web/README.md §HTTP API。
library;

import 'dart:convert';

import '../../../core/jsons.dart';
import '../../../core/net/http.dart';
import '../../models/drama.dart';

/// 一页数据
class HongguoBridgePage {
  const HongguoBridgePage({
    required this.items,
    required this.page,
    required this.totalPages,
    this.total = 0,
    this.hasMore = false,
  });

  final List<Drama> items;
  final int page;
  final int totalPages;
  final int total;
  final bool hasMore;
}

class HongguoBridgeApi {
  HongguoBridgeApi._();

  static final HongguoBridgeApi instance = HongguoBridgeApi._();

  /// 服务地址。默认本机 8787，可用环境变量 HONGGUO_BRIDGE_URL 覆盖。
  static String get baseUrl {
    const fromEnv = String.fromEnvironment('HONGGUO_BRIDGE_URL');
    if (fromEnv.isNotEmpty) return fromEnv;
    return 'http://127.0.0.1:8787';
  }

  static const Duration _timeout = Duration(seconds: 20);

  /// 频道：对应 hongguo-web 的 classes / filters
  static const List<({String id, String label})> channels = [
    (id: 'short', label: '热门'),
    (id: 'rank_hot', label: '短剧热播'),
    (id: 'human', label: '真人剧'),
    (id: 'comic', label: '漫剧'),
    (id: 'ai', label: 'AI 剧'),
  ];

  /// 分类推荐（首页）
  Future<HongguoBridgePage> home({int page = 1}) async {
    final payload = await _get('/api/home', {
      'source': 'hongguo',
      'page': '$page',
    });
    return _page(payload, page);
  }

  /// 频道 / 榜单（category?tid=）
  Future<HongguoBridgePage> category(String tid, {int page = 1}) async {
    final payload = await _get('/api/category', {
      'source': 'hongguo',
      'tid': tid,
      'page': '$page',
    });
    return _page(payload, page);
  }

  /// 搜索
  Future<HongguoBridgePage> search(String keyword, {int page = 1}) async {
    if (keyword.trim().isEmpty) {
      return const HongguoBridgePage(items: [], page: 1, totalPages: 0);
    }
    final payload = await _get('/api/search', {
      'source': 'hongguo',
      'q': keyword.trim(),
      'page': '$page',
    });
    return _page(payload, page);
  }

  /// 详情：返回 Drama（分集 id 放在 vids 里，供选集使用）
  Future<Drama> detail(String id) async {
    final payload = await _get('/api/detail', {
      'source': 'hongguo',
      'id': id,
    });
    if (payload is! Map) throw HttpError('剧集详情为空');
    final episodes = _episodeIds(payload['episodes']);
    final remark = strOf(payload['remarks']);
    final countMatch = RegExp(r'(\d+)\s*集').firstMatch(remark);
    final episodeCount = countMatch != null
        ? int.tryParse(countMatch.group(1) ?? '') ?? episodes.length
        : episodes.length;

    return Drama(
      id: strOf(payload['id']).isNotEmpty ? strOf(payload['id']) : id,
      title: strOf(payload['title']),
      intro: strOf(payload['desc']),
      cover: _cleanUrl(strOf(payload['cover'])),
      episodeCount: episodeCount,
      category: _textList(payload['tags']).take(3).join(' · '),
      source: 'web',
      heatText: remark,
      tags: _textList(payload['tags']),
      vids: episodes,
      webPath: '/player/$id',
    );
  }

  /// 取播放地址：返回本地服务的流路径（如 /api/stream/<epId>?q=auto）
  Future<String?> playUrl(String episodeId) async {
    final payload = await _get('/api/play', {'id': episodeId});
    if (payload is! Map) return null;
    final url = strOf(payload['url']);
    if (url.isEmpty) return null;
    if (url.startsWith('http')) return url;
    return '$baseUrl$url';
  }

  /// 本地服务是否可用
  Future<bool> isAvailable() async {
    try {
      final res = await _get('/health', const {});
      return res is Map && res['ok'] == true;
    } catch (_) {
      return false;
    }
  }

  // ------------------------------------------------------------------ 内部

  Future<Object?> _get(String path, Map<String, String> params) async {
    final query = params.entries
        .map((e) => '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}')
        .join('&');
    final url = '$baseUrl$path${query.isEmpty ? '' : '?$query'}';
    late HttpResult res;
    try {
      res = await (HttpReq.get(url)..timeout = _timeout).send();
    } on HttpError catch (e) {
      if (e.message.contains('网络不可用') || e.message.contains('请求失败')) {
        throw HttpError('请先启动 hongguo-web 服务（$baseUrl）');
      }
      rethrow;
    } on Object catch (_) {
      throw HttpError('请先启动 hongguo-web 服务（$baseUrl）');
    }
    if (res.status == 404) throw HttpError('hongguo-web 服务没有这个接口：$path');
    if (res.status != 200) throw HttpError('hongguo-web 返回 HTTP ${res.status}');
    if (res.bytes.isEmpty) throw HttpError('hongguo-web 返回空响应');
    final payload = jsonDecode(res.text);
    if (payload is Map && payload['error'] != null) {
      throw HttpError('hongguo-web：${strOf(payload['error'])}');
    }
    return payload;
  }

  HongguoBridgePage _page(Object? payload, int fallbackPage) {
    if (payload is! Map) throw HttpError('hongguo-web 返回异常数据');
    final rows = payload['items'];
    if (rows is! List) throw HttpError('hongguo-web 没有返回列表');
    final items = <Drama>[];
    final seen = <String>{};
    for (final row in rows) {
      if (row is! Map) continue;
      final id = strOf(row['id']);
      if (id.isEmpty || !seen.add(id)) continue;
      items.add(_fromItem(Map<String, dynamic>.from(row)));
    }
    return HongguoBridgePage(
      items: items,
      page: _int(payload['page'], fallback: fallbackPage),
      totalPages: _int(payload['totalPages'], fallback: 1),
      total: _int(payload['total']),
      hasMore: payload['hasMore'] == true,
    );
  }

  static Drama _fromItem(Map<String, dynamic> m) {
    final tags = _textList(m['tags']);
    final score = numOf(m['score']);
    return Drama(
      id: strOf(m['id']),
      title: strOf(m['title']),
      intro: strOf(m['desc']),
      cover: _cleanUrl(strOf(m['cover'])),
      episodeCount: _int(m['episodeCount'], fallback: _countFromRemark(strOf(m['remarks']))),
      category: tags.take(3).join(' · '),
      source: 'web',
      score: score > 0 ? score.toStringAsFixed(1) : '',
      heatText: strOf(m['heat']).isNotEmpty ? strOf(m['heat']) : strOf(m['remarks']),
      tags: tags,
      rank: _int(m['rank']),
      webPath: '/player/${strOf(m['id'])}',
    );
  }

  static int _countFromRemark(String remark) {
    final match = RegExp(r'(\d+)\s*集').firstMatch(remark);
    return match == null ? 0 : int.tryParse(match.group(1) ?? '') ?? 0;
  }

  static List<String> _episodeIds(Object? value) {
    if (value is! List) return const [];
    final out = <String>[];
    for (final row in value) {
      if (row is Map) {
        final id = strOf(row['id']);
        if (id.isNotEmpty) out.add(id);
      } else {
        final id = strOf(row);
        if (id.isNotEmpty) out.add(id);
      }
    }
    return out;
  }

  static List<String> _textList(Object? value) {
    if (value is! List) return const [];
    return value.map(strOf).map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
  }

  static int _int(Object? value, {int fallback = 0}) {
    final n = num.tryParse(strOf(value))?.toInt();
    return n == null || n <= 0 ? fallback : n;
  }

  static String _cleanUrl(String value) => value
      .replaceAll(r'\u002F', '/')
      .replaceAll(r'\/', '/')
      .replaceAll(r'\u0026', '&')
      .replaceAll('&amp;', '&');
}
