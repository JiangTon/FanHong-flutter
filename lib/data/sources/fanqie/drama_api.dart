/// 短剧接口。
///
/// 和书共用一套 App 网关，但走的是「视频」语义：
/// - 列表 / 搜索：`/bookapi/search/tab/v` 的 `tab_type=11`（短剧 tab）
/// - 详情：`/bookapi/detail/v`（返回 book_name / chapter_number / roles 等）
/// - 剧集：`fanqienovel.com/api/reader/directory/detail`（chapterListWithVolume）
/// - 单集：`/reader/batch_full/v`，解密后是一段视频模型（含 vid、时长、清晰度）
///
/// 播放流本身由官方客户端的播放器 SDK 用 vid 另取，HTTP 层不直接下发地址，
/// 所以这里只提供到「单集元数据」为止，播放交给系统/浏览器。
library;

import 'dart:convert';

import '../../../core/jsons.dart';
import '../../../core/net/http.dart';
import '../../models/drama.dart';
import 'app_api.dart';

class DramaSearchResult {
  const DramaSearchResult({required this.list, required this.passback, required this.hasMore});

  final List<Drama> list;
  final int passback;
  final bool hasMore;
}

class DramaApi {
  DramaApi._();

  static final DramaApi instance = DramaApi._();

  static const String _webHost = 'https://fanqienovel.com';

  static const Map<String, String> _webHeaders = {
    'User-Agent': 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 '
        '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
    'Accept': 'application/json, text/plain, */*',
    'Referer': 'https://fanqienovel.com/',
    'Cookie': 'novel_web_id=1234567890123',
  };

  /// 短剧搜索。`passback` 用上一次结果里回填的值翻页。
  Future<DramaSearchResult> search(String query, {int passback = 0, String tabType = '11'}) async {
    final payload = await AppApi.instance.getWebJson('/bookapi/search/tab/v', extra: {
      'query': query,
      'passback': '$passback',
      'selected_items': '',
      'tab_type': tabType,
    });
    final tabs = payload['search_tabs'];
    if (tabs is! List) return const DramaSearchResult(list: [], passback: 0, hasMore: false);
    Map? tab;
    for (final t in tabs) {
      if (t is Map && numOf(t['tab_type']).toInt().toString() == tabType) {
        tab = t;
        break;
      }
    }
    if (tab == null) return const DramaSearchResult(list: [], passback: 0, hasMore: false);

    final cells = tab['data'];
    final out = <Drama>[];
    final seen = <String>{};
    if (cells is List) {
      for (final cell in cells) {
        // 大多数卡是单部剧；「猜你想看」那种卡里一次带多部
        for (final drama in _dramasOfCell(cell)) {
          if (drama.title.isEmpty || !seen.add('${drama.id}/${drama.title}')) continue;
          out.add(drama);
        }
      }
    }
    final next = numOf(tab['passback']).toInt();
    return DramaSearchResult(
      list: out,
      passback: next > 0 ? next : passback + out.length,
      hasMore: truthy(tab['has_more']) && out.isNotEmpty,
    );
  }

  /// 短剧详情
  Future<Drama> detail(String id) async {
    final payload = await AppApi.instance.getWebJson('/bookapi/detail/v', extra: {'book_id': id});
    final data = payload['data'];
    if (data is! Map) throw HttpError('短剧详情为空，可能是 id 不对或接口调整');
    return _fromDetail(id, data);
  }

  /// 剧集列表
  Future<List<DramaEpisode>> episodes(String id) async {
    final res = await HttpReq.get('$_webHost/api/reader/directory/detail?bookId=$id')
        .withHeaders(_webHeaders)
        .send();
    if (res.bytes.isEmpty) throw HttpError('剧集接口返回空响应');
    final payload = res.json;
    final data = payload is Map ? payload['data'] : null;
    if (data is! Map) throw HttpError('剧集接口返回异常');

    final out = <DramaEpisode>[];
    final volumes = data['chapterListWithVolume'];
    if (volumes is List) {
      for (final vol in volumes) {
        if (vol is! List) continue;
        for (final ch in vol) {
          if (ch is! Map) continue;
          final itemId = strOf(ch['itemId']);
          if (itemId.isEmpty) continue;
          out.add(DramaEpisode(
            id: itemId,
            title: strOf(ch['title']),
            index: out.length,
            needPay: numOf(ch['needPay']) > 0 || ch['isChapterLock'] == true,
          ));
        }
      }
    }
    if (out.isEmpty) {
      final ids = data['allItemIds'];
      if (ids is List) {
        for (var i = 0; i < ids.length; i++) {
          final itemId = strOf(ids[i]);
          if (itemId.isEmpty) continue;
          out.add(DramaEpisode(id: itemId, title: '第${i + 1}集', index: i));
        }
      }
    }
    return out;
  }

  /// 单集视频模型。拿不到（会员集/下架）时返回 null。
  Future<DramaVideo?> video(String episodeId, String dramaId) async {
    final Map<String, String> got;
    try {
      got = await AppApi.instance.fetchChapters([episodeId], dramaId, maxRounds: 1);
    } catch (_) {
      return null;
    }
    final raw = got[episodeId];
    if (raw == null || raw.isEmpty) return null;

    final json = _extractJson(raw);
    if (json == null) return null;
    return _fromVideoModel(json);
  }

  // ------------------------------------------------------------------ 解析

  /// 一个 cell 里可能装着多部剧：369 卡是单部（video_data 数组里只有一项），
  /// 393「猜你想看」卡是若干部。
  List<Drama> _dramasOfCell(Object? cell) {
    if (cell is! Map) return const [];
    final out = <Drama>[];
    final own = _fromCell(cell);
    if (own != null) out.add(own);

    final guess = cell['guess_you_like_data'];
    if (guess is List) {
      for (final item in guess) {
        if (item is! Map) continue;
        final nested = _fromCell(item);
        if (nested != null) out.add(nested);
      }
    }
    return out;
  }

  Drama? _fromCell(Object? cell) {
    if (cell is! Map) return null;
    final fallbackId = strOf(cell['book_id']).isNotEmpty ? strOf(cell['book_id']) : strOf(cell['search_result_id']);

    // 369 / 532 这类短剧卡：完整信息在 video_data。
    // 注意它是数组（通常只有一项），当成 Map 取会一部都解析不出来。
    var video = cell['video_data'];
    if (video is List && video.isNotEmpty) video = video.first;
    if (video is Map) {
      // 短剧卡有两种下发结构：
      //   A（完整）：series_title / series_intro / series_cover / episode_cnt / series_play_cnt
      //   B（精简）：title / cover / sub_title("都市日常·全77集") / raw_book_name
      // 两种都要认，否则一半的卡会变成空标题被过滤掉。
      final title = _firstText([video['series_title'], video['title'], video['raw_book_name']]);
      final cover = _firstText([video['series_cover'], video['cover']]);
      final subTitle = strOf(video['sub_title']);
      final id = _firstText([video['series_id_str']]);

      var episodes = numOf(video['episode_cnt']).toInt();
      final fromSub = RegExp(r'全\s*(\d+)\s*集').firstMatch(subTitle);
      if (episodes == 0 && fromSub != null) {
        episodes = int.tryParse(fromSub.group(1) ?? '') ?? 0;
      }

      var category = _categoryOf(video['secondary_infos']) ?? '';
      if (category.isEmpty && subTitle.isNotEmpty) {
        category = subTitle.split('·').first.trim();
      }

      return Drama(
        id: id.isNotEmpty ? id : fallbackId,
        title: title,
        intro: _firstText([video['series_intro']]),
        cover: cover,
        episodeCount: episodes,
        role: _firstText([video['role']]),
        category: category,
        playCount: numOf(video['series_play_cnt']).toInt(),
        durationSeconds: numOf(video['duration']).toInt(),
      );
    }

    // 462 预约卡：信息在 subscribe_items
    final subs = cell['subscribe_items'];
    if (subs is List && subs.isNotEmpty && subs.first is Map) {
      final first = subs.first as Map;
      return Drama(
        id: fallbackId,
        title: strOf(first['name']),
        cover: strOf(first['cover']),
        intro: strOf(first['sub_info']),
      );
    }

    // 少数情况走 book_data（老卡片格式）
    final book = cell['book_data'];
    if (book is Map) {
      return Drama(
        id: strOf(book['book_id']).isNotEmpty ? strOf(book['book_id']) : fallbackId,
        title: strOf(book['book_name']),
        intro: strOf(book['abstract']),
        cover: strOf(book['thumb_url']),
        episodeCount: numOf(book['chapter_number']).toInt(),
        playCount: numOf(book['read_count']).toInt(),
        durationSeconds: numOf(book['duration']).toInt(),
      );
    }
    return null;
  }

  /// 取第一个非空文本（同一个含义在不同卡片里字段名不一样）
  String _firstText(List<Object?> values) {
    for (final v in values) {
      final text = strOf(v).trim();
      if (text.isNotEmpty) return text;
    }
    return '';
  }

  Drama _fromDetail(String id, Map data) {
    final categories = <String>[];
    final cats = data['category_v2'];
    if (cats is List) {
      for (final c in cats) {
        if (c is Map) {
          final name = strOf(c['Name']);
          if (name.isNotEmpty && !categories.contains(name)) categories.add(name);
        }
      }
    }
    // 有些剧 category_v2 是空的，分类只在 category_schema 里（[{name: 都市日常}]）
    if (categories.isEmpty) {
      final schema = data['category_schema'];
      final raw = schema is String ? schema : (schema is List ? '$schema'.replaceAll("'", '"') : '');
      if (raw.isNotEmpty) {
        try {
          final decoded = jsonDecode(raw);
          if (decoded is List) {
            for (final c in decoded) {
              if (c is! Map) continue;
              final name = strOf(c['name']);
              if (name.isNotEmpty && !categories.contains(name)) categories.add(name);
            }
          }
        } catch (_) {
          // schema 不是合法 JSON 就跳过，分类留空比报错好
        }
      }
    }
    final roles = data['roles'];
    final roleText = roles is List ? roles.take(4).map(strOf).where((e) => e.isNotEmpty).join('、') : '';

    return Drama(
      id: id,
      title: strOf(data['book_name']),
      intro: strOf(data['abstract']),
      cover: strOf(data['thumb_url']).isNotEmpty ? strOf(data['thumb_url']) : strOf(data['audio_thumb_uri']),
      episodeCount: numOf(data['chapter_number']).toInt(),
      role: roleText,
      category: categories.join(' · '),
      durationSeconds: numOf(data['duration']).toInt(),
      producer: strOf(data['media_name']),
    );
  }

  String? _categoryOf(Object? infos) {
    if (infos is! List) return null;
    final names = <String>[];
    for (final info in infos) {
      if (info is! Map) continue;
      // data_type 3 是分类标签，13 是「全 xx 集」这种提示
      if (numOf(info['data_type']) == 3) {
        final text = strOf(info['content']);
        if (text.isNotEmpty) names.add(text);
      }
    }
    return names.isEmpty ? null : names.join(' · ');
  }

  /// 单集正文里是一段 `<blk>{json}</blk>`，把 JSON 抠出来
  Map<String, dynamic>? _extractJson(String raw) {
    final start = raw.indexOf('{');
    final end = raw.lastIndexOf('}');
    if (start < 0 || end <= start) return null;
    var body = raw.substring(start, end + 1);
    if (body.contains('&#')) body = _unescape(body);
    try {
      final decoded = jsonDecode(body);
      return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
    } catch (_) {
      return null;
    }
  }

  DramaVideo? _fromVideoModel(Map<String, dynamic> json) {
    final vid = strOf(json['vid']);
    if (vid.isEmpty) return null;
    final sizes = <String, int>{};
    final raw = json['video_size'];
    if (raw is Map) {
      for (final e in raw.entries) {
        final v = e.value;
        if (v is Map && numOf(v['file_size']) > 0) {
          sizes['${e.key}'] = numOf(v['file_size']).toInt();
        }
      }
    }
    return DramaVideo(
      vid: vid,
      rootVid: strOf(json['root_vid']),
      duration: numOf(json['duration']),
      width: numOf(json['width']).toInt(),
      height: numOf(json['height']).toInt(),
      md5: strOf(json['md5']),
      sizes: sizes,
    );
  }

  /// 只处理接口里实际会出现的几个实体
  String _unescape(String s) => s
      .replaceAll('&#34;', '"')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&apos;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&amp;', '&');
}
