/// 红果短剧官网（hongguoduanju.com）SSR 数据源。
///
/// 为什么单独有一条通道：番茄 App 网关的短剧搜索只给卡片，而官网把
/// 分类推荐、热播榜、详情（含评分/演员/分集 vid）直接渲染进页面的
/// `_ROUTER_DATA`，纯 HTTP GET 即可，不需要 x-argus / x-medusa 签名。
///
/// 实测结论（见 docs/API-NOTES.md §11）：
/// - 可用：`/category`、`/rank/*`、`/detail`、`/player/*` 页面的 `_ROUTER_DATA`
/// - 不可用：App 播放接口（multi_video_model / video_model / video_tab），
///   即便注册设备并用 V5 / 551 全套签名，仍返回 HTTP 200 + 空 body。
///   所以这里只做到「分集 vid + 官方播放页链接」，不假装能拿到视频地址。
library;

import 'dart:convert';

import '../../../core/jsons.dart';
import '../../../core/net/http.dart';
import '../../models/drama.dart';

/// 一页官网数据
class HongguoPage {
  const HongguoPage({
    required this.items,
    required this.page,
    required this.totalPages,
    this.total = 0,
  });

  final List<Drama> items;
  final int page;
  final int totalPages;
  final int total;

  bool get hasMore => totalPages <= 0 ? false : page < totalPages;
}

/// 榜单路由（官网 `/rank/<route>`）
class HongguoRank {
  const HongguoRank(this.id, this.label);

  final String id;
  final String label;

  static const List<HongguoRank> all = [
    HongguoRank('hot-drama', '短剧热播'),
    HongguoRank('hot-real-drama', '真人剧'),
    HongguoRank('hot-comic-drama', '漫剧'),
    HongguoRank('hot-ai-drama', 'AI 剧'),
  ];
}

class HongguoWebApi {
  HongguoWebApi._();

  static final HongguoWebApi instance = HongguoWebApi._();

  static const String host = 'https://hongguoduanju.com';

  static const String _searchUa = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/122.0.0.0 Safari/537.36';

  static const Map<String, String> _headers = {
    'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
        '(KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
    'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
    'Accept-Language': 'zh-CN,zh;q=0.9',
  };

  /// 官方播放页：桌面端内嵌不了官方播放器，交给系统浏览器打开。
  static String playerUrl(String seriesId) => '$host/player/$seriesId';
  static String detailUrl(String seriesId) => '$host/detail?series_id=$seriesId';

  /// 官网网页播放通道：内置取播放地址，不依赖任何外部服务/签名。
  ///
  /// `POST /api/video/protected/fallback-play-info`，body `{"item_id":"<vid>"}`，
  /// 带浏览器 UA + Referer/Origin，直接返回明文 mp4 的 `main_url`（约 6 分钟有效）。
  /// hongguo-web 项目里也是优先走这条（见其 vendor/hongguo.cjs `webPlayStream`）。
  static const String _playApi = '$host/api/video/protected/fallback-play-info';
  static const String _playUa = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36 Edg/131.0.0.0';

  Future<String?> playUrl(String vid) async {
    final id = vid.trim();
    if (id.isEmpty) return null;
    final req = HttpReq(_playApi).post(utf8.encode(jsonEncode({'item_id': id})));
    req.timeout = const Duration(seconds: 20);
    req.withHeaders({
      'User-Agent': _playUa,
      'Content-Type': 'application/json',
      'Referer': '$host/',
      'Origin': host,
    });
    final res = await req.send();
    if (res.status != 200 || res.bytes.isEmpty) return null;
    final payload = jsonDecode(res.text);
    if (payload is! Map) return null;
    final url = strOf(payload['main_url']);
    return url.startsWith('http') ? url : null;
  }

  /// 分类推荐，支持页码（实测 page=2 生效，共 34 页 / 800 部）。
  Future<HongguoPage> category({int page = 1, String sortType = '1'}) async {
    final query = <String, String>{
      'tab': '1',
      'sort_type': sortType,
      'page': '$page',
    };
    final data = await _routerData('$host/category?${_query(query)}');
    final node = _loaderNode(data, 'recommendList');
    if (node == null) throw HttpError('官网分类数据结构已变化');
    final list = node['recommendList'];
    if (list is! List) throw HttpError('官网分类没有推荐列表');
    final pagination = node['pagination'] is Map ? node['pagination'] as Map : const {};
    return HongguoPage(
      items: _dramas(list, rankMode: false),
      page: numOf(pagination['pageNum']).toInt() > 0 ? numOf(pagination['pageNum']).toInt() : page,
      totalPages: numOf(pagination['totalPages']).toInt(),
      total: numOf(pagination['total']).toInt(),
    );
  }

  /// 榜单，例如 hot-drama / hot-real-drama。
  Future<HongguoPage> rank(String route, {int page = 1}) async {
    if (!RegExp(r'^[a-z0-9-]+$').hasMatch(route)) {
      throw HttpError('不支持的榜单');
    }
    final suffix = page > 1 ? '?page=$page' : '';
    final data = await _routerData('$host/rank/$route$suffix');
    final node = _loaderNode(data, 'rankList');
    if (node == null) throw HttpError('官网榜单数据结构已变化');
    final content = node['content'] is Map ? node['content'] as Map : node;
    final list = content['rankList'] ?? node['rankList'];
    if (list is! List) throw HttpError('官网榜单没有列表');
    final pagination = content['pagination'] is Map ? content['pagination'] as Map : const {};
    return HongguoPage(
      items: _dramas(list, rankMode: true),
      page: numOf(node['pageNum']).toInt() > 0 ? numOf(node['pageNum']).toInt() : page,
      totalPages: numOf(pagination['totalPages']).toInt(),
      total: numOf(pagination['total']).toInt(),
    );
  }

  /// 官网搜索 API（搜索页本身是客户端渲染，SSR 里没有数据）。
  ///
  /// 实测 `GET /api/search/result?aid=8662&query=<词>&page=N`，10 条/页，
  /// 返回 `searchList`，每条 `video_data` 里是完整的 series_* 字段族。
  Future<HongguoPage> search(String keyword, {int page = 1}) async {
    final query = keyword.trim();
    if (query.isEmpty) return const HongguoPage(items: [], page: 1, totalPages: 0);
    final url = '$host/api/search/result?${_query({
          'aid': '8662',
          'query': query,
          'page': '$page',
        })}';
    final res = await HttpReq.get(url).withHeaders({
      'User-Agent': _searchUa,
      'Accept': 'application/json, text/plain, */*',
      'Accept-Language': 'zh-CN,zh;q=0.9',
      'Referer': '$host/',
    }).send();
    if (res.status != 200) throw HttpError('官网搜索返回 HTTP ${res.status}');
    if (res.bytes.isEmpty) throw HttpError('官网搜索返回空响应');
    return parseSearchPayload(res.json, fallbackPage: page);
  }

  /// 可单测：把 `/api/search/result` 的响应解析成分页结果。
  static HongguoPage parseSearchPayload(Object? payload, {int fallbackPage = 1}) {
    if (payload is! Map) throw HttpError('官网搜索返回异常数据');
    final code = strOf(payload['code']);
    if (code.isNotEmpty) throw HttpError('官网搜索暂不可用：$code ${strOf(payload['message'])}');
    final list = payload['searchList'];
    if (list is! List) throw HttpError('官网搜索没有结果列表');

    final items = <Drama>[];
    final seen = <String>{};
    for (final row in list) {
      if (row is! Map) continue;
      var video = row['video_data'];
      if (video is! Map || video.isEmpty) video = row;
      final item = Map<String, dynamic>.from(video);
      // 搜索结果里 series_id 偶尔只在 keyword 字段上
      final id = _firstText([item['series_id'], row['series_id'], row['keyword']]);
      if (id.isEmpty || !RegExp(r'^\d{6,}$').hasMatch(id) || !seen.add(id)) continue;
      final drama = _fromSeries(item, id);
      if (drama.title.isEmpty) continue;
      items.add(drama);
    }
    return HongguoPage(
      items: items,
      page: numOf(payload['pageNum']).toInt() > 0 ? numOf(payload['pageNum']).toInt() : fallbackPage,
      totalPages: numOf(payload['totalPages']).toInt(),
      total: numOf(payload['totalCount']).toInt(),
    );
  }

  /// 详情：官网直接给 seriesDetail，含可播放分集 vid_list。
  Future<Drama> detail(String seriesId) async {
    final data = await _routerData('$host/detail?series_id=${Uri.encodeQueryComponent(seriesId)}');
    final node = _loaderNode(data, 'seriesDetail');
    if (node == null) throw HttpError('官网详情数据结构已变化');
    final detail = node['seriesDetail'];
    if (detail is Map) {
      return _fromSeries(Map<String, dynamic>.from(detail), seriesId);
    }
    // /player/<id> 页也带 seriesDetail，作为兜底
    final player = await _routerData('$host/player/$seriesId');
    final playerNode = _loaderNode(player, 'seriesDetail');
    final playerDetail = playerNode?['seriesDetail'];
    if (playerDetail is Map) {
      return _fromSeries(Map<String, dynamic>.from(playerDetail), seriesId);
    }
    throw HttpError('没有找到这部剧的详情');
  }

  // ------------------------------------------------------------------ SSR

  /// 取页面并抠出 `_ROUTER_DATA = {...}` 里的 JSON。
  ///
  /// 页面里同一标记出现十几次（还有 JS 引用），只有第一次是赋值；
  /// 用括号配对从第一个 `{` 扫到配平处，跳过字符串里的括号。
  Future<Map<String, dynamic>> _routerData(String url) async {
    final req = HttpReq.get(url)..timeout = const Duration(seconds: 15);
    final res = await req.withHeaders(_headers).send();
    if (res.status != 200) throw HttpError('官网返回 HTTP ${res.status}');
    if (res.bytes.isEmpty) throw HttpError('官网返回空响应');
    final html = res.text;
    final marker = html.indexOf('_ROUTER_DATA =');
    if (marker < 0) throw HttpError('官网页面没有路由数据');
    final decoded = _extractAssignedJson(html, marker);
    if (decoded == null) throw HttpError('官网路由数据解析失败');
    return decoded;
  }

  /// 可单测：从含标记的 HTML 片段里抠出赋值的 JSON 对象。
  static Map<String, dynamic>? extractRouterData(String html) {
    final marker = html.indexOf('_ROUTER_DATA =');
    if (marker < 0) return null;
    return _extractAssignedJson(html, marker);
  }

  static Map<String, dynamic>? _extractAssignedJson(String source, int marker) {
    final start = source.indexOf('{', marker);
    if (start < 0) return null;
    var depth = 0;
    var quote = false;
    var escaped = false;
    for (var i = start; i < source.length; i++) {
      final ch = source.codeUnitAt(i);
      if (quote) {
        if (escaped) {
          escaped = false;
        } else if (ch == 0x5C) {
          escaped = true;
        } else if (ch == 0x22) {
          quote = false;
        }
        continue;
      }
      if (ch == 0x22) {
        quote = true;
      } else if (ch == 0x7B || ch == 0x5B) {
        depth++;
      } else if (ch == 0x7D || ch == 0x5D) {
        depth--;
        if (depth == 0) {
          try {
            final value = jsonDecode(source.substring(start, i + 1));
            return value is Map ? Map<String, dynamic>.from(value) : null;
          } catch (_) {
            return null;
          }
        }
      }
    }
    return null;
  }

  /// loaderData 的 key 会随页面变（category_$ / rank_hot-drama/page /
  /// detail_page / player_(series_id)\page），所以按内容找节点而不是写死 key。
  static Map<String, dynamic>? _loaderNode(Map<String, dynamic> router, String childKey) {
    final loader = router['loaderData'];
    if (loader is! Map) return null;
    for (final value in loader.values) {
      if (value is! Map) continue;
      final node = Map<String, dynamic>.from(value);
      if (node.containsKey(childKey)) return node;
      final content = node['content'];
      if (content is Map && content.containsKey(childKey)) {
        return Map<String, dynamic>.from(content);
      }
    }
    return null;
  }

  static String _query(Map<String, String> values) => values.entries
      .map((e) => '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}')
      .join('&');

  // ------------------------------------------------------------------ 解析

  List<Drama> _dramas(List<dynamic> rows, {required bool rankMode}) {
    final out = <Drama>[];
    final seen = <String>{};
    for (final row in rows) {
      if (row is! Map) continue;
      final item = Map<String, dynamic>.from(row);
      final rank = rankMode ? numOf(item['rank']).toInt() : 0;
      final drama = rankMode ? _fromRank(item, rank) : _fromSeries(item, '');
      if (drama.id.isEmpty || drama.title.isEmpty) continue;
      if (!seen.add(drama.id)) continue;
      out.add(drama);
    }
    return out;
  }

  /// 分类推荐 / 详情：series_* 字段族
  static Drama _fromSeries(Map<String, dynamic> m, String fallbackId) {
    final id = _firstText([m['series_id'], m['series_id_str'], fallbackId]);
    final tags = _textList(m['tags']);
    final celebrities = <String>[];
    final cast = m['celebrities'];
    if (cast is List) {
      for (final person in cast) {
        if (person is! Map) continue;
        final name = strOf(person['nickname']).trim();
        if (name.isNotEmpty && !celebrities.contains(name)) celebrities.add(name);
      }
    }
    final rating = numOf(m['rating']);
    final like = numOf(m['series_like_count']);
    final favorite = numOf(m['series_favorite_count']);
    final vids = _textList(m['vid_list']);

    return Drama(
      id: id,
      title: _firstText([m['series_name'], m['series_title'], m['name']]),
      intro: _firstText([m['series_intro'], m['intro'], m['description']]),
      cover: _cleanUrl(_firstText([m['series_cover'], m['cover']])),
      episodeCount: numOf(m['episode_cnt']).toInt(),
      role: celebrities.join('、'),
      category: tags.take(3).join(' · '),
      playCount: like > 0 ? like.toInt() : favorite.toInt(),
      source: 'web',
      score: rating > 0 ? rating.toStringAsFixed(1).replaceAll(RegExp(r'\.0$'), '') : '',
      heatText: strOf(m['episode_right_text']),
      tags: tags,
      rank: 0,
      vids: vids,
      webPath: id.isEmpty ? '' : '/detail?series_id=$id',
    );
  }

  /// 榜单：字段是另一套（title / seriesId / scoreText / heatText / episodeVids）
  static Drama _fromRank(Map<String, dynamic> m, int rank) {
    final id = _firstText([m['seriesId'], m['series_id'], m['id']]);
    final tags = _textList(m['tags']);
    final score = strOf(m['scoreText']).replaceAll('分', '').trim();
    final vids = _textList(m['episodeVids']);
    final playHref = strOf(m['playHref']);
    final href = strOf(m['href']);

    return Drama(
      id: id,
      title: _firstText([m['title'], m['series_name']]),
      intro: _firstText([m['description'], m['intro']]),
      cover: _cleanUrl(_firstText([m['cover'], m['seriesCover']])),
      episodeCount: numOf(m['episodeCount']).toInt(),
      category: tags.take(3).join(' · '),
      source: 'web',
      score: score,
      heatText: _firstText([m['heatText'], m['primaryMetricText'], m['favoriteText']]),
      tags: tags,
      rank: rank,
      vids: vids,
      webPath: playHref.isNotEmpty ? playHref : href,
    );
  }

  static List<String> _textList(Object? value) {
    if (value is! List) return const <String>[];
    return value.map(strOf).map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
  }

  static String _firstText(List<Object?> values) {
    for (final v in values) {
      final text = strOf(v).trim();
      if (text.isNotEmpty) return text;
    }
    return '';
  }

  /// SSR 里 URL 被双重转义过：`https:\u002F\u002F...`、`\\/`、HTML 实体
  static String _cleanUrl(String value) => value
      .replaceAll(r'\u002F', '/')
      .replaceAll(r'\/', '/')
      .replaceAll(r'\u0026', '&')
      .replaceAll('&amp;', '&')
      .replaceAll(r'\u0026', '&');
}
