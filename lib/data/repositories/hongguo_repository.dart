/// 红果官网短剧数据的取数与缓存。
///
/// 官网 SSR 通道稳定且无需签名，作为短剧页主数据源；失败时才回退到
/// 原来的番茄题材聚合（DramaRepository.featured），保证界面不空白。
library;

import '../models/drama.dart';
import '../sources/fanqie/hongguo_web_api.dart';
import 'drama_repository.dart';

class HongguoRepository {
  HongguoRepository._();

  static final HongguoRepository instance = HongguoRepository._();

  static const Duration _ttl = Duration(minutes: 15);

  final Map<String, _Entry<HongguoPage>> _pages = {};
  final Map<String, _Entry<Drama>> _details = {};
  final Map<String, Future<HongguoPage>> _inflight = {};

  /// 分类推荐。官网失败时回退到番茄题材聚合。
  Future<HongguoPage> category({int page = 1, bool refresh = false}) async {
    final key = 'category/$page';
    final hit = _fresh(_pages[key]);
    if (hit != null && !refresh) return hit;
    try {
      final result = await _dedupe(key, () => HongguoWebApi.instance.category(page: page));
      _pages[key] = _Entry(result);
      return result;
    } catch (_) {
      if (page > 1) rethrow;
      // 首页兜底：用旧的多题材聚合，包成单页
      final fallback = await DramaRepository.instance.featured(refresh: refresh);
      return HongguoPage(items: fallback, page: 1, totalPages: 1, total: fallback.length);
    }
  }

  /// 榜单。官网失败时不静默伪装成功，交给页面显示错误 + 重试。
  Future<HongguoPage> rank(String route, {int page = 1, bool refresh = false}) async {
    final key = 'rank/$route/$page';
    final hit = _fresh(_pages[key]);
    if (hit != null && !refresh) return hit;
    final result = await _dedupe(key, () => HongguoWebApi.instance.rank(route, page: page));
    _pages[key] = _Entry(result);
    return result;
  }

  /// 详情（含分集 vid）。优先官网，失败时回退番茄详情。
  Future<Drama> detail(String seriesId, {Drama? preview, bool refresh = false}) async {
    final hit = _fresh(_details[seriesId]);
    if (hit != null && !refresh) return _merge(hit, preview);
    try {
      final drama = await HongguoWebApi.instance.detail(seriesId);
      _details[seriesId] = _Entry(drama);
      return _merge(drama, preview);
    } catch (_) {
      final fallback = await DramaRepository.instance.detail(seriesId, refresh: refresh);
      return _merge(fallback, preview);
    }
  }

  /// 官网分集 vid → 选集列表；没有 vid 时回退番茄目录。
  Future<List<DramaEpisode>> episodes(Drama drama) async {
    if (drama.vids.isNotEmpty) {
      return [
        for (var i = 0; i < drama.vids.length; i++)
          DramaEpisode(id: drama.vids[i], title: '第${i + 1}集', index: i),
      ];
    }
    return DramaRepository.instance.episodes(drama.id);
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
    if (preview == null || !preview.isWeb) return detail;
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
