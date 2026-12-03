/// 番茄网页端（fanqienovel.com）接口：详情、目录、搜索兜底、分类排行、段评表情。
library;

import 'dart:convert';
import 'dart:math';

import '../../../core/jsons.dart';
import '../../../core/net/http.dart';
import '../../models/book.dart';
import '../../models/library.dart';
import 'font_decode.dart';

const String webHost = 'https://fanqienovel.com';
const String webUA =
    'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';

class WebApi {
  WebApi._();

  static final WebApi instance = WebApi._();

  final Random _rand = Random();

  /// 书页 10 分钟内共用一次请求：详情页要同时取详情和目录，进阅读页又取一次目录
  final Map<String, ({DateTime at, Future<Map<String, dynamic>> data})> _pageCache = {};

  Future<(String, Map<String, String>)> _request(String path) async {
    final res = await HttpReq.get('$webHost${encodeUri(path)}')
        .withHeaders({
          'User-Agent': webUA,
          'Accept': 'text/html,application/xhtml+xml',
          'Accept-Language': 'zh-CN,zh;q=0.9',
          'Cookie': 'novel_web_id=${_rand.nextInt(1 << 32)}',
        })
        .send();
    return (res.text, res.headers);
  }

  /// 取页面里的 window.__INITIAL_STATE__，按花括号配对截出 JSON
  Map<String, dynamic>? _extractState(String html) {
    const marker = 'window.__INITIAL_STATE__=';
    final start = html.indexOf(marker);
    if (start < 0) return null;
    final from = start + marker.length;
    var depth = 0;
    var end = from;
    for (var i = from; i < html.length; i++) {
      final c = html.codeUnitAt(i);
      if (c == 0x7B) depth++;
      if (c == 0x7D) depth--;
      if (depth == 0) {
        end = i + 1;
        break;
      }
    }
    final raw = html.substring(from, end).replaceAll(RegExp(r'\bundefined\b'), 'null');
    final decoded = jsonDecode(raw);
    return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
  }

  Book? _normalizeWebBook(Object? raw) {
    if (raw is! Map) return null;
    final m = raw;
    // 番茄的约定：0 = 已完结，1 = 连载中（书页文案已核对）。
    // 字段缺失时按连载处理，避免把没标状态的新书写成「已完结」。
    final rawStatus = m['creationStatus'] ?? m['creation_status'];
    final ongoing = rawStatus == null || numOf(rawStatus) != 0;
    final id = strOf(or([m['bookId'], m['book_id']]));
    if (id.isEmpty) return null;
    return Book(
      id: id,
      title: strOf(or([m['bookName'], m['book_name']])),
      author: strOf(m['author']),
      cover: strOf(or([m['thumbUri'], m['thumbUrl'], m['thumb_url']])),
      description: strOf(m['abstract']),
      category: strOf(m['category']),
      wordCount: numOf(or([m['wordNumber'], m['word_number'], m['word_count'], 0])).toInt(),
      readCount: numOf(or([m['readCount'], m['read_count'], 0])).toInt() > 0
          ? numOf(or([m['readCount'], m['read_count'], 0])).toInt()
          : null,
      status: ongoing ? '连载中' : '已完结',
      latestChapter: strOf(or([m['lastChapterTitle'], m['last_chapter_title']])),
    );
  }

  /// 书页状态（详情 + 目录）
  Future<Map<String, dynamic>> _pageState(String bookId) {
    final hit = _pageCache[bookId];
    if (hit != null && DateTime.now().difference(hit.at) < const Duration(minutes: 10)) {
      return hit.data;
    }
    final future = () async {
      final (html, _) = await _request('/page/$bookId');
      final state = _extractState(html);
      if (state == null || !truthy(state['page'])) {
        throw HttpError('书页解析失败');
      }
      return state;
    }();
    _pageCache[bookId] = (at: DateTime.now(), data: future);
    future.catchError((e) {
      _pageCache.remove(bookId);
      throw e;
    });
    return future;
  }

  Future<Book?> getBookDetail(String bookId) async {
    try {
      final state = await _pageState(bookId);
      return _normalizeWebBook(state['page']);
    } catch (_) {
      return null;
    }
  }

  Future<List<Chapter>> getChapters(String bookId) async {
    try {
      final state = await _pageState(bookId);
      final page = state['page'] as Map? ?? const {};
      final out = <Chapter>[];
      var index = 0;
      final volumes = page['chapterListWithVolume'];
      if (volumes is List) {
        for (final vol in volumes) {
          if (vol is! List) continue;
          for (final ch in vol) {
            if (ch is! Map || !truthy(ch['itemId'])) continue;
            out.add(Chapter(
              id: strOf(ch['itemId']),
              title: truthy(ch['title']) ? strOf(ch['title']) : '第${index + 1}章',
              bookId: bookId,
              index: index,
              isVip: truthy(ch['needPay']),
            ));
            index++;
          }
        }
      }
      if (out.isEmpty && page['itemIds'] is List) {
        final ids = page['itemIds'] as List;
        for (var i = 0; i < ids.length; i++) {
          out.add(Chapter(id: strOf(ids[i]), title: '第${i + 1}章', bookId: bookId, index: i));
        }
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  /// 网页搜索：搜索页是客户端渲染，SSR 常拿不到结果，退而在首页推荐里按书名/作者过滤
  Future<List<Book>> search(String query) async {
    try {
      final (html, _) = await _request('/search/$query');
      final state = _extractState(html);
      final list = state?['search']?['searchBookList'];
      if (list is List && list.isNotEmpty) {
        return list.map(_normalizeWebBook).whereType<Book>().toList();
      }
      final (homeHtml, _) = await _request('/');
      final home = _extractState(homeHtml)?['home'];
      if (home is! Map) return const [];
      final q = query.toLowerCase();
      final seen = <String>{};
      final out = <Book>[];
      for (final key in ['boyList', 'girlList', 'readRankList', 'newRankList', 'topRankList', 'weekList']) {
        final arr = home[key];
        if (arr is! List) continue;
        for (final raw in arr) {
          if (raw is! Map) continue;
          final name = strOf(or([raw['bookName'], raw['book_name']])).toLowerCase();
          final author = strOf(raw['author']).toLowerCase();
          if (!name.contains(q) && !author.contains(q)) continue;
          final book = _normalizeWebBook(raw);
          if (book != null && seen.add(book.id)) out.add(book);
        }
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  // ------------------------------------------------------------------ 网页正文（兜底）
  /// 网页正文带字体加密，这里做一次字体表解码；漫画章节是图片清单
  Future<ChapterContent> getChapterContent(String itemId) async {
    try {
      final (body, _) = await _request('/reader/$itemId');
      final state = _extractState(body);
      final chapter = state?['reader']?['chapterData'];
      if (chapter is! Map || !truthy(chapter)) return const ChapterContent();
      final raw = strOf(chapter['content']);
      if (raw.trimLeft().startsWith('{')) {
        final images = parseComicImages(decodeFontText(raw));
        if (images != null) return ChapterContent(images: images);
      }
      return ChapterContent(content: _cleanContent(decodeFontText(raw)));
    } catch (_) {
      return const ChapterContent();
    }
  }

  String _cleanContent(String html) {
    var s = html.replaceAll(RegExp(r'<img[^>]*>'), '');
    s = s.replaceAll(RegExp(r'</?(p|div|br|header|footer|section)[^>]*>', caseSensitive: false), '\n');
    s = s.replaceAll(RegExp(r'<[^>]+>'), '');
    s = s.replaceAll('&nbsp;', ' ').replaceAll('&amp;', '&').replaceAll('&lt;', '<').replaceAll('&gt;', '>');
    return s.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
  }

  // ------------------------------------------------------------------ 榜单
  static const List<RankBoardMeta> _rankBoards = [
    RankBoardMeta(id: 'recommend', name: '推荐榜', desc: '根据实时阅读热度排行 | 实时更新'),
    RankBoardMeta(id: 'finish', name: '完本榜', desc: '根据实时阅读人气排行 | 实时更新'),
    RankBoardMeta(id: 'tomato', name: '番茄榜', desc: '番茄小说官方权威榜单'),
    RankBoardMeta(id: 'dark_horse', name: '黑马榜', desc: '根据昨日新增阅读人数排行'),
    RankBoardMeta(id: 'hot_search', name: '热搜榜', desc: '根据昨日搜索次数排行'),
    RankBoardMeta(id: 'audio_hot', name: '听书榜', desc: '根据实时听书热度排行 | 实时更新'),
    RankBoardMeta(id: 'top', name: '巅峰榜', desc: '番茄综合得分排行'),
    RankBoardMeta(id: 'male_pick', name: '男频高分', desc: '男频口碑好书'),
    RankBoardMeta(id: 'male_new', name: '男频新上', desc: '最新上架 · 热门飙升'),
    RankBoardMeta(id: 'female_pick', name: '女频高分', desc: '女频口碑好书'),
    RankBoardMeta(id: 'female_new', name: '女频新上', desc: '最新上架 · 热门飙升'),
  ];

  List<RankBoardMeta> rankBoards() => _rankBoards;

  static const Map<String, (String, int)?> _boardCells = {
    'recommend': ('6800923207869136909', 0),
    'finish': ('6800923207869136909', 1),
    'tomato': ('6800923207869136909', 2),
    'dark_horse': ('6800923207869136909', 3),
    'hot_search': ('6800923207869136909', 4),
    'audio_hot': ('6812858334333370375', 0),
    'top': null,
    'male_pick': ('6862907148259557384', 0),
    'male_new': ('6862911337765273608', 0),
    'female_pick': ('6862908054241804295', 0),
    'female_new': ('6862913558984785934', 0),
  };

  /// 榜单书目。App 侧 cell 一次给全（30 本左右），榜内不翻页
  Future<List<Book>> rankBoard(String id) async {
    final cell = _boardCells[id];
    if (cell == null) {
      if (id == 'top') return _topBoard();
      return const [];
    }
    try {
      const query = 'aid=1967&iid=0&version_code=57700&update_version_code=57700';
      final path =
          '/reading/bookapi/bookmall/cell/change/v:version/?$query&cell_gender=1&change_type=1&cell_id=${cell.$1}&cell_sub_id=${cell.$2}&offset=0&limit=30';
      final (text, _) = await _request(path);
      final v = jsonDecode(text);
      final view = v['data']?['cell_view'];
      final first = view['cell_data'] is List && (view['cell_data'] as List).isNotEmpty
          ? view['cell_data'][0]
          : const {};
      final raw = truthy(first['book_data']) ? first['book_data'] : view['book_data'];
      final out = <Book>[];
      if (raw is List) {
        for (final item in raw) {
          final book = _normalizeWebBook(item);
          if (book == null) continue;
          final n = numOf(item['read_count']);
          out.add(n > 0 ? _withReadCount(book, n.toInt()) : book);
        }
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  Book _withReadCount(Book b, int n) => Book(
        id: b.id,
        title: b.title,
        author: b.author,
        cover: b.cover,
        description: b.description,
        category: b.category,
        wordCount: b.wordCount,
        status: b.status,
        latestChapter: b.latestChapter,
        readCount: n,
      );

  Future<List<Book>> _topBoard() async {
    try {
      final (text, _) = await _request('/api/author/misc/top_book_list/v1/?limit=200&offset=0');
      final v = jsonDecode(text);
      final list = v['book_list'];
      if (list is! List) return const [];
      return list.map(_normalizeWebBook).whereType<Book>().toList();
    } catch (_) {
      return const [];
    }
  }

  /// 分类：分组 id 即性别参数（1 男频 / 0 女频）
  static const List<Map<String, dynamic>> categories = [
    {
      'id': '1',
      'name': '男频',
      'children': [
        {'id': '1141', 'name': '西方奇幻'},
        {'id': '1140', 'name': '东方仙侠'},
        {'id': '8', 'name': '科幻末世'},
        {'id': '261', 'name': '都市日常'},
        {'id': '124', 'name': '都市修真'},
        {'id': '1014', 'name': '都市高武'},
        {'id': '273', 'name': '历史古代'},
        {'id': '27', 'name': '战神赘婿'},
        {'id': '263', 'name': '都市种田'},
        {'id': '258', 'name': '传统玄幻'},
        {'id': '272', 'name': '历史脑洞'},
        {'id': '539', 'name': '悬疑脑洞'},
        {'id': '262', 'name': '都市脑洞'},
        {'id': '257', 'name': '玄幻脑洞'},
        {'id': '751', 'name': '悬疑灵异'},
        {'id': '504', 'name': '抗战谍战'},
        {'id': '746', 'name': '游戏体育'},
        {'id': '718', 'name': '动漫衍生'},
        {'id': '1016', 'name': '男频衍生'},
      ],
    },
    {
      'id': '0',
      'name': '女频',
      'children': [
        {'id': '1139', 'name': '古风世情'},
        {'id': '8', 'name': '科幻末世'},
        {'id': '746', 'name': '游戏体育'},
        {'id': '1015', 'name': '女频衍生'},
        {'id': '248', 'name': '玄幻言情'},
        {'id': '23', 'name': '种田'},
        {'id': '79', 'name': '年代'},
        {'id': '267', 'name': '现言脑洞'},
        {'id': '246', 'name': '宫斗宅斗'},
        {'id': '539', 'name': '悬疑脑洞'},
        {'id': '253', 'name': '古言脑洞'},
        {'id': '24', 'name': '快穿'},
        {'id': '749', 'name': '青春甜宠'},
        {'id': '745', 'name': '星光璀璨'},
        {'id': '747', 'name': '女频悬疑'},
        {'id': '750', 'name': '职场婚恋'},
        {'id': '748', 'name': '豪门总裁'},
        {'id': '1017', 'name': '民国言情'},
      ],
    },
  ];

  /// 分类排行：rankId 与官网路径一致，性别_榜单_分类，如 1_2_1141（2 阅读榜 / 1 新书榜）
  Future<({List<Book> books, bool hasMore})> categoryRanking(String rankId, int page) async {
    try {
      final parts = rankId.split('_');
      final gender = parts.isNotEmpty ? parts[0] : '';
      final mold = parts.length > 1 ? parts[1] : '';
      final cid = parts.length > 2 ? parts[2] : '';
      const size = 30;
      final offset = page * size;
      final (text, _) = await _request(
        '/api/rank/category/list?app_id=2503&rank_list_type=3&offset=$offset&limit=$size'
        '&category_id=$cid&rank_version=&gender=$gender&rankMold=$mold',
      );
      final v = jsonDecode(text);
      final data = v['data'];
      final list = data['book_list'];
      final books = <Book>[];
      if (list is List) {
        for (final raw in list) {
          if (raw is! Map) continue;
          final decoded = Map<String, dynamic>.from(raw);
          for (final k in ['bookName', 'author', 'abstract', 'lastChapterTitle']) {
            if (raw[k] is String) decoded[k] = decodeFontText(raw[k] as String);
          }
          final b = _normalizeWebBook(decoded);
          if (b != null) books.add(b);
        }
      }
      final total = numOf(data['total_num']).toInt();
      return (books: books, hasMore: offset + books.length < total);
    } catch (_) {
      return (books: const <Book>[], hasMore: false);
    }
  }

  /// 段评表情：番茄没有公开接口，借用抖音网页版的表情图（同属字节）
  Map<String, String>? _emojiCache;

  Future<Map<String, String>> emojis() async {
    if (_emojiCache != null) return _emojiCache!;
    try {
      final res = await HttpReq.get('https://www.douyin.com/aweme/v1/web/emoji/list')
          .withHeaders({'User-Agent': webUA})
          .send();
      final v = res.json;
      final map = <String, String>{};
      final list = v?['emoji_list'];
      if (list is List) {
        for (final e in list) {
          final url = e['emoji_url']?['url_list'];
          if (truthy(e['display_name']) && url is List && url.isNotEmpty) {
            map[strOf(e['display_name'])] = strOf(url[0]);
          }
        }
      }
      const aliases = {
        '[吃瓜]': '[吃瓜群众]',
        '[酷]': '[酷拽]',
        '[哭]': '[流泪]',
        '[笑]': '[微笑]',
        '[爱慕]': '[色]',
        '[盯]': '[看]',
      };
      aliases.forEach((name, target) {
        if (!map.containsKey(name) && map.containsKey(target)) {
          map[name] = map[target]!;
        }
      });
      if (map.isEmpty) return const {};
      _emojiCache = map;
      return map;
    } catch (_) {
      return const {};
    }
  }
}

/// 漫画章节的正文是一份图片清单 JSON：App 接口给 picInfos，网页给 skeleton（顺序）加 materials。
/// 两边签名地址都指向加密图片且几天后过期；按 md5 取 novel-pic 原图是明文、不过期。
List<ComicImage>? parseComicImages(String text) {
  if (!text.trimLeft().startsWith('{')) return null;
  final dynamic v;
  try {
    v = jsonDecode(text);
  } catch (_) {
    return null;
  }
  if (v is! Map) return null;

  ComicImage? image(Object? d) {
    if (d is! Map) return null;
    final md5 = strOf(d['md5']);
    if (md5.isEmpty) return null;
    return ComicImage(
      url: 'https://p3-novel.byteimg.com/origin/novel-pic/$md5',
      width: numOf(d['width']).toInt(),
      height: numOf(d['height']).toInt(),
    );
  }

  final out = <ComicImage>[];
  final picInfos = v['picInfos'];
  if (picInfos is List) {
    for (final d in picInfos) {
      final img = image(d);
      if (img != null) out.add(img);
    }
  } else {
    final skeleton = v['skeleton']?['data'];
    final materials = v['materials'];
    if (skeleton is List && materials is Map) {
      for (final s in skeleton) {
        if (s is! Map) continue;
        final key = strOf(s['elementInfo']);
        final img = image(materials[key]?['data']);
        if (img != null) out.add(img);
      }
    }
  }
  return out.isEmpty ? null : out;
}
