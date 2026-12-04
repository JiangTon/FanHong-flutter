/// 番茄账号：扫码登录 + 云书架 / 阅读历史 / 进度同步。
///
/// 登录走字节 passport 网页扫码流程，拿到 sessionid 等 Cookie；
/// 书架与进度走 fanqienovel.com 的 reading 接口（只认 Cookie，不需要签名）。
library;

import 'dart:convert';

import '../../../core/jsons.dart';
import '../../../core/net/http.dart';
import '../../../core/storage/json_store.dart';
import '../../../core/storage/paths.dart';
import '../../models/book.dart';
import '../../models/library.dart';
import 'web_api.dart';

const String _base = 'https://fanqienovel.com';
const String _loginPage = 'https://fanqienovel.com/main/writer/login';
const String _shelfParams = 'aid=1967&iid=0&version_code=57700&update_version_code=57700';
const List<String> _sessionKeys = ['sessionid', 'sessionid_ss', 'sid_tt'];

class AccountApi {
  AccountApi._();

  static final AccountApi instance = AccountApi._();

  final Map<String, String> _jar = {};
  FqUser? _user;
  bool _loaded = false;
  bool _loading = false;

  String get _file => AppPaths.instance.dataFile('account.json');

  Future<void> _ensureLoaded() async {
    if (_loaded || _loading) return;
    _loading = true;
    try {
      final data = await JsonStore.read(_file);
      if (data is Map) {
        final jar = data['jar'];
        if (jar is Map) {
          jar.forEach((k, v) => _jar['$k'] = strOf(v));
        }
        final u = data['user'];
        if (u is Map && truthy(u)) _user = FqUser.fromJson(Map<String, dynamic>.from(u));
      }
    } finally {
      _loaded = true;
      _loading = false;
    }
  }

  Future<void> _persist() async {
    await JsonStore.write(_file, {'jar': _jar, 'user': _user?.toJson()});
  }

  bool get loggedIn => _sessionKeys.any((k) => (_jar[k] ?? '').isNotEmpty);

  FqUser? get user => _user;

  String get cookieHeader => _jar.entries.map((e) => '${e.key}=${e.value}').join('; ');

  Future<String> cookieForRequest() async {
    await _ensureLoaded();
    return loggedIn ? cookieHeader : '';
  }

  void _mergeCookies(Map<String, String> headers) {
    final raw = headers['set-cookie'];
    if (raw == null || raw.isEmpty) return;
    // 多个 Set-Cookie 在 dart:io 里被合并成一个字符串，按 ", " 粗分后取每段的 name=value
    for (final line in raw.split(RegExp(r',(?=\s*[A-Za-z0-9_\-]+=)'))) {
      final parts = line.split(';');
      final pair = parts.first;
      final i = pair.indexOf('=');
      if (i <= 0) continue;
      final name = pair.substring(0, i).trim();
      final value = pair.substring(i + 1).trim();
      final expired = parts.skip(1).any((a) => RegExp(r'^\s*max-age=0\s*$', caseSensitive: false).hasMatch(a));
      if (value.isEmpty || expired) {
        _jar.remove(name);
      } else {
        _jar[name] = value;
      }
    }
  }

  Future<HttpResult> _request(
    String url, {
    Map<String, dynamic>? body,
    bool manual = false,
    String referer = 'https://fanqienovel.com/',
  }) async {
    await _ensureLoaded();
    final req = HttpReq.get(url)
      ..withHeaders({
        'User-Agent': webUA,
        'Accept': 'application/json, text/plain, */*',
        'Accept-Language': 'zh-CN,zh;q=0.9',
        'Referer': referer,
        'Origin': _base,
      })
      ..follow = !manual;
    if (loggedIn) req.withHeaders({'Cookie': cookieHeader});
    final csrf = _jar['passport_csrf_token'];
    if (csrf != null) req.withHeaders({'x-tt-passport-csrf-token': csrf});
    if (body != null) {
      req.withHeaders({'Content-Type': 'application/json;charset=UTF-8'});
      req.post(utf8.encode(jsonEncode(body)));
    }
    final res = await req.send();
    _mergeCookies(res.headers);
    return res;
  }

  Future<dynamic> _requestJson(String url, {Map<String, dynamic>? body}) async {
    final res = await _request(url, body: body);
    final decoded = res.json;
    if (decoded == null) throw HttpError('接口返回非 JSON（HTTP ${res.status}）');
    return decoded;
  }

  String _passportQuery(List<MapEntry<String, String>> extra) {
    final pairs = <MapEntry<String, String>>[
      const MapEntry('passport_jssdk_version', '3.0.16'),
      const MapEntry('passport_jssdk_type', 'normal'),
      const MapEntry('aid', '2503'),
      const MapEntry('language', 'zh'),
      const MapEntry('account_sdk_source', 'web'),
      ...extra,
    ];
    return formEncode(pairs);
  }

  // ------------------------------------------------------------------ 登录
  /// 申请登录二维码：返回 token / 图片 base64 / 有效期
  Future<({String token, String image, int expireSeconds})> getQrcode() async {
    _jar.clear();
    _user = null;
    await _persist();
    await _request(_loginPage, referer: _loginPage);
    final json = await _requestJson(
      '$_base/passport/web/get_qrcode/?${_passportQuery([
        const MapEntry('need_logo', 'true'),
        MapEntry('next', '$_base/'),
      ])}',
      body: null,
    );
    final d = json is Map ? json['data'] : null;
    if (json is! Map || strOf(json['message']) != 'success' || d is! Map || !truthy(d['token']) || !truthy(d['qrcode'])) {
      final why = d is Map && truthy(d['description'])
          ? strOf(d['description'])
          : (json is Map && truthy(json['message']) ? strOf(json['message']) : '未知错误');
      throw HttpError('获取二维码失败：$why');
    }
    return (
      token: strOf(d['token']),
      image: 'data:image/png;base64,${strOf(d['qrcode'])}',
      expireSeconds: numOf(d['expire_time']).toInt(),
    );
  }

  /// 手动跟随重定向，保留每一跳的 Set-Cookie（sessionid 可能在任意一跳下发）
  Future<void> _followRedirects(String first) async {
    var url = first;
    for (var i = 0; i < 6; i++) {
      if (url.isEmpty) return;
      final HttpResult res;
      try {
        res = await _request(url, manual: true, referer: _loginPage);
      } catch (_) {
        return;
      }
      if (loggedIn) return;
      final loc = res.headers['location'];
      if (loc == null || loc.isEmpty) return;
      url = Uri.parse(url).resolve(loc).toString();
    }
  }

  /// 轮询扫码状态：new / scanned / expired / success / error
  Future<({String status, FqUser? user, String? message})> checkQrcode(String token) async {
    final res = await _request(
      '$_base/passport/web/check_qrconnect/?${_passportQuery([
        MapEntry('token', token),
        MapEntry('next', '$_base/'),
      ])}',
      manual: true,
      referer: _loginPage,
    );
    final decoded = res.json;
    final data = decoded is Map ? decoded['data'] : null;
    final status = strOf(data is Map ? data['status'] : '');

    if (!loggedIn && (status == 'confirmed' || status == 'success') && data is Map && truthy(data['redirect_url'])) {
      await _followRedirects(strOf(data['redirect_url']));
    }
    if (loggedIn) {
      await _persist();
      final u = await getUser();
      return (status: 'success', user: u, message: null);
    }
    if (status == 'expired') return (status: 'expired', user: null, message: null);
    if (status == 'scanned') return (status: 'scanned', user: null, message: null);
    if (data is Map && truthy(data['error_code']) && status != 'new') {
      final msg = truthy(data['description']) ? strOf(data['description']) : '登录失败（${strOf(data['error_code'])}）';
      return (status: 'error', user: null, message: msg);
    }
    return (status: 'new', user: null, message: null);
  }

  Future<FqUser?> getUser() async {
    await _ensureLoaded();
    if (!loggedIn) return null;
    try {
      final json = await _requestJson('$_base/api/user/info/v2');
      final d = json is Map ? json['data'] : null;
      if (json is Map && numOf(json['code']) == 0 && d is Map && truthy(d['id'])) {
        _user = FqUser(
          id: strOf(d['id']),
          name: truthy(d['name']) ? strOf(d['name']) : '番茄用户',
          avatar: strOf(d['avatar']),
          isVip: truthy(d['isVip']),
        );
        await _persist();
      } else if (json is Map && strOf(json['message']).contains('登录')) {
        await logout();
        return null;
      }
    } catch (_) {
      // 网络失败时沿用本地缓存的用户信息
    }
    return _user;
  }

  Future<void> logout() async {
    if (loggedIn) {
      try {
        await _request('$_base/passport/web/logout/?${_passportQuery(const [])}');
      } catch (_) {}
    }
    _jar.clear();
    _user = null;
    await JsonStore.remove(_file);
  }

  // ------------------------------------------------------------------ 云书架
  void _ensureLogin() {
    if (!loggedIn) throw HttpError('未登录番茄账号');
  }

  void _checkCode(dynamic json, String action) {
    final code = numOf(json is Map ? json['code'] : null);
    if (code == 0) return;
    if (code == 101108 || code == 101119) throw HttpError('番茄登录已失效，请重新登录');
    final why = json is Map && truthy(json['message']) ? strOf(json['message']) : '${code.toInt()}';
    throw HttpError('$action失败：$why');
  }

  String _normalizeCover(String url) {
    final m = RegExp(r'(novel-(?:pic|static)/[^~?#]+)').firstMatch(url);
    if (m == null) return url;
    return 'https://p6-novel.byteimg.com/${m.group(1)}~tplv-shrink:320:0.image';
  }

  String _iso(int ms) => DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true).toIso8601String();

  /// 云书架（按加入顺序），附每本书的云端阅读进度
  Future<List<BookshelfItem>> getCloudShelf() async {
    await _ensureLoaded();
    _ensureLogin();
    final info = await _requestJson('$_base/reading/bookapi/bookshelf/info/v:version/?$_shelfParams');
    _checkCode(info, '获取书架');
    final d = info['data'];
    final list = d is List ? d : d['book_shelf_info'];
    if (list is! List) return const [];
    final now = DateTime.now().millisecondsSinceEpoch;
    final entries = <_Entry>[];
    for (final b in list) {
      if (b is! Map || !truthy(b['book_id'])) continue;
      final type = b['book_type'] == null ? '0' : strOf(b['book_type']);
      if (type != '0') continue;
      final added = numOf(b['add_shelf_time']) * 1000;
      entries.add(_Entry(
        id: strOf(b['book_id']),
        addedMs: added > 0 ? added.toInt() : now,
        groupId: strOf(b['group_id']),
        groupName: strOf(b['group_name']),
      ));
    }
    return _buildItems(entries);
  }

  /// 阅读历史：含没加入书架、只点开过封面的书，按阅读时间倒序
  Future<List<BookshelfItem>> getReadHistory() async {
    await _ensureLoaded();
    _ensureLogin();
    final entries = <_Entry>[];
    final seen = <String>{};
    var offset = 0;
    for (var page = 0; page < 20; page++) {
      final json = await _requestJson(
        '$_base/reading/bookapi/read_history/list/v:version/?$_shelfParams'
        '&book_type=0&limit=0&offset=$offset&is_first_load=${page == 0}'
        '&last_min_read_timestamp_ms=0&full_field=true&query_soft_deleted=false',
      );
      _checkCode(json, '获取阅读历史');
      final d = json['data'];
      final list = d is Map ? d['data_list'] : null;
      if (list is List) {
        for (final h in list) {
          if (h is! Map || truthy(h['is_delete'])) continue;
          if (h['book_type'] != null && strOf(h['book_type']) != '0') continue;
          final id = truthy(h['book_id_str']) ? strOf(h['book_id_str']) : strOf(h['book_id']);
          if (id.isEmpty || !seen.add(id)) continue;
          final t = numOf(h['read_timestamp_ms']).toInt();
          entries.add(_Entry(id: id, addedMs: t, readMs: t));
        }
      }
      final next = d is Map ? numOf(d['next_offset']).toInt() : 0;
      if (list is! List || list.isEmpty || !truthy(d is Map ? d['has_more'] : false) || next <= offset) break;
      offset = next;
    }
    entries.sort((a, b) => b.readMs.compareTo(a.readMs));
    return _buildItems(entries);
  }

  Future<List<BookshelfItem>> _buildItems(List<_Entry> entries) async {
    if (entries.isEmpty) return const [];
    dynamic progressJson;
    try {
      progressJson = await _requestJson('$_base/api/reader/book/progress');
    } catch (_) {
      progressJson = null;
    }
    final progressMap = <String, Map>{};
    final pdata = progressJson is Map ? progressJson['data'] : null;
    if (pdata is List) {
      for (final p in pdata) {
        if (p is Map) progressMap[strOf(p['book_id'])] = p;
      }
    }

    final details = <String, Map>{};
    for (var i = 0; i < entries.length; i += 50) {
      final chunk = entries.sublist(i, (i + 50).clamp(0, entries.length));
      final books = chunk.map((e) {
        final itemId = strOf(progressMap[e.id]?['item_id']);
        return {'book_id': e.id, 'item_id': itemId.isEmpty ? '0' : itemId};
      }).toList();
      final json = await _requestJson('$_base/api/bookshelf/multidetail', body: {'books': books});
      final data = json is Map ? json['data'] : null;
      final list = data is Map ? data['detail_list'] : null;
      if (list is List) {
        for (final item in list) {
          if (item is Map) details[strOf(item['book_id'])] = item;
        }
      }
    }

    final out = <BookshelfItem>[];
    for (final e in entries) {
      final item = details[e.id] ?? const {};
      final progress = progressMap[e.id] ?? const {};
      final read = numOf(progress['read_timestamp']) * 1000;
      final readMs = e.readMs > 0 ? e.readMs : (read > 0 ? read.toInt() : e.addedMs);
      final itemId = truthy(progress['item_id']) && strOf(progress['item_id']) != '0' ? strOf(progress['item_id']) : '';
      final readProgress = numOf(progress['read_progress']);
      final ratio = (readProgress / (readProgress > 1 ? 10000 : 1)).clamp(0.0, 1.0);
      String pickOf(Object? a, Object? b) => truthy(a) ? strOf(a) : strOf(b);
      out.add(BookshelfItem(
        book: Book(
          id: e.id,
          title: pickOf(item['book_name'], null),
          author: strOf(item['author']),
          cover: _normalizeCover(pickOf(item['thumb_url'], null)),
          description: pickOf(item['abstract'], item['book_abstract_v2']),
          category: strOf(item['category']),
          wordCount: numOf(item['word_number']).toInt(),
          status: strOf(item['creation_status']) == '0' ? '已完结' : '连载中',
          latestChapter: strOf(item['last_chapter_title']),
        ),
        lastReadChapterId: itemId,
        lastReadChapterTitle: itemId.isEmpty ? '' : strOf(item['item_show_title']),
        progress: ratio,
        addedAt: _iso(e.addedMs),
        updatedAt: _iso(readMs),
        groupId: e.groupId,
        groupName: e.groupName,
      ));
    }
    return out;
  }

  Future<void> addToCloudShelf(String bookId) async {
    await _ensureLoaded();
    _ensureLogin();
    final json = await _requestJson(
      '$_base/reading/bookapi/bookshelf/add/v:version?$_shelfParams',
      body: {
        'identify_data': [
          {
            'asterisked': false,
            'modify_time': DateTime.now().millisecondsSinceEpoch,
            'book_type': 0,
            'book_id': bookId,
          }
        ],
        'add_book_source': 0,
      },
    );
    _checkCode(json, '加入书架');
  }

  Future<void> removeFromCloudShelf(String bookId) async {
    await _ensureLoaded();
    _ensureLogin();
    final json = await _requestJson(
      '$_base/reading/bookapi/bookshelf/delete/v:version?$_shelfParams',
      body: {
        'identify_data': [
          {'book_id': bookId}
        ]
      },
    );
    _checkCode(json, '移出书架');
  }

  /// 上报阅读进度：index 是章节序号，progress 是整书进度（0~1）
  Future<void> updateProgress({
    required String bookId,
    required String itemId,
    required int index,
    required double progress,
  }) async {
    await _ensureLoaded();
    _ensureLogin();
    final json = await _requestJson(
      '$_base/api/reader/book/update_progress',
      body: {
        'book_id': bookId,
        'item_id': itemId,
        'read_progress': (progress * 10000).round(),
        'index': index,
        'read_timestamp': '${DateTime.now().millisecondsSinceEpoch ~/ 1000}',
        'genre_type': 0,
      },
    );
    _checkCode(json, '同步进度');
  }
}

class _Entry {
  _Entry({required this.id, required this.addedMs, this.readMs = 0, this.groupId = '', this.groupName = ''});
  final String id;
  final int addedMs;
  final int readMs;

  /// 云书架分组（group_id / group_name），无分组时为空串
  final String groupId;
  final String groupName;
}
