/// 红果短剧数据的取数与缓存（全部内置，不依赖外部服务）。
///
/// 数据来自 hongguoduanju.com 的 SSR 与搜索 API，播放地址来自官网网页播放通道，
/// 都在本应用内直接完成（见 hongguo_web_api.dart）。
library;

import 'dart:async';

import '../models/drama.dart';
import '../sources/fanqie/hongguo_web_api.dart';

class HongguoRepository {
  HongguoRepository._();

  static final HongguoRepository instance = HongguoRepository._();

  static const Duration _ttl = Duration(minutes: 15);

  final Map<String, _Entry<HongguoPage>> _pages = {};
  final Map<String, _Entry<Drama>> _details = {};
  final Map<String, Future<String?>> _plays = {};

  /// 分类推荐
  Future<HongguoPage> category({int page = 1, bool refresh = false}) async {
    return _loadPage('category/$page', () => HongguoWebApi.instance.category(page: page), refresh);
  }

  /// 榜单
  Future<HongguoPage> rank(String route, {int page = 1, bool refresh = false}) async {
    return _loadPage('rank/$route/$page', () => HongguoWebApi.instance.rank(route, page: page), refresh);
  }

  /// 搜索
  Future<HongguoPage> search(String keyword, {int page = 1, bool refresh = false}) async {
    final query = keyword.trim();
    if (query.isEmpty) return const HongguoPage(items: [], page: 1, totalPages: 0);
    return _loadPage('search/$query/$page', () => HongguoWebApi.instance.search(query, page: page), refresh);
  }

  /// 详情（含分集 vid）
  Future<Drama> detail(String seriesId, {Drama? preview, bool refresh = false}) async {
    final hit = _fresh(_details[seriesId]);
    if (hit != null && !refresh) return _merge(hit, preview);
    final drama = await HongguoWebApi.instance.detail(seriesId);
    _details[seriesId] = _Entry(drama);
    return _merge(drama, preview);
  }

  /// 官网分集 vid → 选集列表
  List<DramaEpisode> episodes(Drama drama) => [
        for (var i = 0; i < drama.vids.length; i++)
          DramaEpisode(id: drama.vids[i], title: '第${i + 1}集', index: i),
      ];

  /// 播放地址：内置官网网页播放通道（同一 vid 短时复用）
  Future<String?> playUrl(String vid) {
    final id = vid.trim();
    final running = _plays[id];
    if (running != null) return running;
    final future = HongguoWebApi.instance.playUrl(id);
    _plays[id] = future;
    // 只在清理用，绝不让 await 等这个派生的 future（曾因此死锁）
    unawaited(future.then((_) => _plays.remove(id), onError: (_) => _plays.remove(id)));
    return future;
  }

  Future<HongguoPage> _loadPage(
    String key,
    Future<HongguoPage> Function() loader,
    bool refresh,
  ) async {
    final hit = _fresh(_pages[key]);
    if (hit != null && !refresh) return hit;
    // 注意：这里不要做 _inflight 去重 + whenComplete，曾导致 await 永久挂起（见 API-NOTES §11.2）。
    final result = await loader();
    _pages[key] = _Entry(result);
    return result;
  }

  static Drama _merge(Drama detail, Drama? preview) {
    if (preview == null) return detail;
    return Drama(
      id: detail.id,
      title: detail.title.isNotEmpty ? detail.title : preview.title,
      intro: detail.intro.isNotEmpty ? detail.intro : preview.intro,
      cover: detail.cover.isNotEmpty ? detail.cover : preview.cover,
      episodeCount: detail.episodeCount > 0 ? detail.episodeCount : preview.episodeCount,
      role: detail.role.isNotEmpty ? detail.role : preview.role,
      category: detail.category.isNotEmpty ? detail.category : preview.category,
      playCount: detail.playCount > 0 ? detail.playCount : preview.playCount,
      durationSeconds: detail.durationSeconds,
      producer: detail.producer,
      source: 'web',
      score: detail.score.isNotEmpty ? detail.score : preview.score,
      heatText: detail.heatText.isNotEmpty ? detail.heatText : preview.heatText,
      tags: detail.tags.isNotEmpty ? detail.tags : preview.tags,
      rank: preview.rank,
      vids: detail.vids.isNotEmpty ? detail.vids : preview.vids,
      webPath: detail.webPath.isNotEmpty ? detail.webPath : preview.webPath,
    );
  }

  T? _fresh<T>(_Entry<T>? entry) {
    if (entry == null) return null;
    if (DateTime.now().difference(entry.at) > _ttl) return null;
    return entry.value;
  }

  void clear() {
    _pages.clear();
    _details.clear();
    _plays.clear();
  }
}

class _Entry<T> {
  _Entry(this.value) : at = DateTime.now();

  final T value;
  final DateTime at;
}
