/// 短剧的取数与缓存：同一部剧的详情、剧集短时间内只拉一次。
library;

import 'dart:async';

import '../models/drama.dart';
import '../sources/fanqie/drama_api.dart';

class DramaRepository {
  DramaRepository._();

  static final DramaRepository instance = DramaRepository._();

  static const Duration _ttl = Duration(minutes: 15);

  /// 首页用的题材词。短剧没有公开榜单接口，用常见题材聚合，
  /// 再按播放量排序，比空白页有用。
  static const List<String> _featuredQueries = [
    '总裁',
    '重生',
    '战神',
    '甜宠',
    '逆袭',
    '穿越',
    '复仇',
    '神医',
  ];

  final Map<String, _Entry<Drama>> _details = {};
  final Map<String, _Entry<List<DramaEpisode>>> _episodes = {};
  final Map<String, DramaVideo?> _videos = {};

  List<Drama>? _featured;
  DateTime? _featuredAt;
  bool _loadingFeatured = false;

  /// 首页短剧：多个题材各取一批，去重后按播放量排
  Future<List<Drama>> featured({bool refresh = false}) async {
    final cached = _featured;
    if (!refresh && cached != null && _featuredAt != null && DateTime.now().difference(_featuredAt!) < _ttl) {
      return cached;
    }
    if (_loadingFeatured && cached != null) return cached;
    _loadingFeatured = true;
    try {
      final seen = <String>{};
      final merged = <Drama>[];
      for (final query in _featuredQueries) {
        try {
          final res = await DramaApi.instance.search(query);
          for (final d in res.list) {
            if (d.id.isEmpty || !seen.add(d.id)) continue;
            merged.add(d);
          }
        } catch (_) {
          // 单个题材失败不影响其它题材
        }
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }
      merged.sort((a, b) => b.playCount.compareTo(a.playCount));
      final out = merged.take(36).toList();
      if (out.isNotEmpty) {
        _featured = out;
        _featuredAt = DateTime.now();
      }
      return out;
    } finally {
      _loadingFeatured = false;
    }
  }

  Future<Drama> detail(String id, {bool refresh = false}) async {
    final hit = _fresh(_details[id]);
    if (hit != null && !refresh) return hit;
    final drama = await DramaApi.instance.detail(id);
    _details[id] = _Entry(drama);
    return drama;
  }

  Future<List<DramaEpisode>> episodes(String id, {bool refresh = false}) async {
    final hit = _fresh(_episodes[id]);
    if (hit != null && !refresh) return hit;
    final list = await DramaApi.instance.episodes(id);
    _episodes[id] = _Entry(list);
    return list;
  }

  /// 单集视频模型。同一集只解析一次，失败也记住，避免反复等网络。
  Future<DramaVideo?> video(String dramaId, String episodeId) async {
    final key = '$dramaId/$episodeId';
    if (_videos.containsKey(key)) return _videos[key];
    final video = await DramaApi.instance.video(episodeId, dramaId);
    _videos[key] = video;
    return video;
  }

  /// 进入详情页时预取剧集，点「选集」不用等
  void warmEpisodes(String id) {
    unawaited(episodes(id).catchError((_) => <DramaEpisode>[]));
  }

  T? _fresh<T>(_Entry<T>? entry) {
    if (entry == null) return null;
    if (DateTime.now().difference(entry.at) > _ttl) return null;
    return entry.value;
  }
}

class _Entry<T> {
  _Entry(this.value) : at = DateTime.now();

  final T value;
  final DateTime at;
}
