/// 红果官网短剧数据的取数与缓存。
///
/// 短剧页的数据全部来自 hongguoduanju.com：分类、榜单、搜索 API、详情、
/// 分集 vid。通道无需签名；失败就直接把错误交给页面，不伪装成空结果，
/// 也不走番茄网关——短剧数据只有这一个来源。
library;

import '../models/drama.dart';
import '../sources/fanqie/hongguo_web_api.dart';

class HongguoRepository {
  HongguoRepository._();

  static final HongguoRepository instance = HongguoRepository._();

  static const Duration _ttl = Duration(minutes: 15);

  final Map<String, _Entry<HongguoPage>> _pages = {};
  final Map<String, _Entry<Drama>> _details = {};
  final Map<String, Future<HongguoPage>> _inflight = {};

  /// 分类推荐
  Future<HongguoPage> category({int page = 1, bool refresh = false}) async {
    return _loadPage('category/$page', () => HongguoWebApi.instance.category(page: page), refresh);
  }

  /// 榜单
  Future<HongguoPage> rank(String route, {int page = 1, bool refresh = false}) async {
    return _loadPage('rank/$route/$page', () => HongguoWebApi.instance.rank(route, page: page), refresh);
  }

  /// 搜索（官网搜索 API，10 条/页）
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

  Future<HongguoPage> _loadPage(
    String key,
    Future<HongguoPage> Function() loader,
    bool refresh,
  ) async {
    final hit = _fresh(_pages[key]);
    if (hit != null && !refresh) return hit;
    final result = await _dedupe(key, loader);
    _pages[key] = _Entry(result);
    return result;
  }

  Future<HongguoPage> _dedupe(String key, Future<HongguoPage> Function() loader) {
    final running = _inflight[key];
    if (running != null) return running;
    // 只保留一个 Future：调用方负责 await/catch，避免额外派生一个没人监听的
    // error future（widget 测试里网络失败会把它当成未捕获异常上报）。
    final future = loader().whenComplete(() => _inflight.remove(key));
    _inflight[key] = future;
    return future;
  }

  /// 列表卡片字段更全时（榜单热度/名次）保留下来，详情只补 intro/vids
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
  }
}

class _Entry<T> {
  _Entry(this.value) : at = DateTime.now();

  final T value;
  final DateTime at;
}
