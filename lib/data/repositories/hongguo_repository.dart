/// 红果短剧数据的取数与缓存。
///
/// 数据全部来自本机 hongguo-web 服务（见 hongguo_bridge_api.dart），
/// Flutter 不直连官网，避免本机网络/代理把请求挂住。
library;

import '../models/drama.dart';
import '../sources/fanqie/hongguo_bridge_api.dart';

class HongguoRepository {
  HongguoRepository._();

  static final HongguoRepository instance = HongguoRepository._();

  static const Duration _ttl = Duration(minutes: 10);

  final Map<String, _Entry<HongguoBridgePage>> _pages = {};
  final Map<String, _Entry<Drama>> _details = {};

  /// 首页 / 频道（tid 为空走 home）
  Future<HongguoBridgePage> category({String tid = 'short', int page = 1, bool refresh = false}) async {
    final key = tid.isEmpty ? 'home/$page' : 'category/$tid/$page';
    return _loadPage(key, () => tid.isEmpty
        ? HongguoBridgeApi.instance.home(page: page)
        : HongguoBridgeApi.instance.category(tid, page: page), refresh);
  }

  /// 榜单：沿用频道接口，tid 是 rank_*
  Future<HongguoBridgePage> rank(String route, {int page = 1, bool refresh = false}) async {
    // 兼容旧路由名（hot-drama → rank_hot）
    final tid = route.startsWith('rank_') ? route : 'rank_hot';
    return category(tid: tid, page: page, refresh: refresh);
  }

  /// 搜索
  Future<HongguoBridgePage> search(String keyword, {int page = 1, bool refresh = false}) async {
    final query = keyword.trim();
    if (query.isEmpty) return const HongguoBridgePage(items: [], page: 1, totalPages: 0);
    return _loadPage('search/$query/$page', () => HongguoBridgeApi.instance.search(query, page: page), refresh);
  }

  /// 详情
  Future<Drama> detail(String seriesId, {Drama? preview, bool refresh = false}) async {
    final hit = _fresh(_details[seriesId]);
    if (hit != null && !refresh) return _merge(hit, preview);
    final drama = await HongguoBridgeApi.instance.detail(seriesId);
    _details[seriesId] = _Entry(drama);
    return _merge(drama, preview);
  }

  /// 详情已带完整分集 id 列表
  List<DramaEpisode> episodes(Drama drama) => [
        for (var i = 0; i < drama.vids.length; i++)
          DramaEpisode(id: drama.vids[i], title: drama.vids.isEmpty ? '' : '第${i + 1}集', index: i),
      ];

  /// 播放地址（走 hongguo-web 的 /api/play）
  Future<String?> playUrl(String episodeId) => HongguoBridgeApi.instance.playUrl(episodeId);

  Future<bool> get serviceAvailable => HongguoBridgeApi.instance.isAvailable();

  Future<HongguoBridgePage> _loadPage(
    String key,
    Future<HongguoBridgePage> Function() loader,
    bool refresh,
  ) async {
    final hit = _fresh(_pages[key]);
    if (hit != null && !refresh) return hit;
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
      role: preview.role,
      category: detail.category.isNotEmpty ? detail.category : preview.category,
      playCount: preview.playCount,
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
