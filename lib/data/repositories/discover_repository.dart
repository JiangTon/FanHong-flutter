/// 发现页的数据源编排：把「榜单」和「二级分类」组合成一次请求。
///
/// 番茄的榜单分散在两套接口上：
/// - App 书城 cell：推荐 / 完本 / 番茄 / 黑马 / 热搜 / 男女频新上，一次给一批，不能按分类筛；
/// - 网页分类排行：性别 × 阅读榜/新书榜 × 分类 id，可翻页，但必须带具体分类。
///
/// 这里把两者合成「榜 + 分类」的二维结构：选「全部」走 App 榜单，
/// 选具体分类走网页分类排行；完本榜的分类结果再按完结状态过滤。
library;

import '../models/book.dart';
import '../sources/fanqie/app_api.dart';
import '../sources/fanqie/web_api.dart';

class RankBoard {
  const RankBoard({required this.id, required this.name, required this.desc, this.hasCategory = true});

  final String id;
  final String name;
  final String desc;

  /// 巅峰榜是综合得分，没有分类维度
  final bool hasCategory;
}

const List<RankBoard> rankBoards = [
  RankBoard(id: 'recommend', name: '推荐榜', desc: '根据实时阅读热度排行 · 实时更新'),
  RankBoard(id: 'finish', name: '完本榜', desc: '已经完结的好书 · 一口气读完'),
  RankBoard(id: 'top', name: '巅峰榜', desc: '番茄综合得分排行', hasCategory: false),
  RankBoard(id: 'new', name: '新书榜', desc: '最新上架 · 热门飙升'),
];

class CategoryDef {
  const CategoryDef({required this.id, required this.name, required this.gender});

  final String id;
  final String name;

  /// '1' 男频 / '0' 女频
  final String gender;

  bool get male => gender == '1';
}

List<CategoryDef> allCategories() {
  final out = <CategoryDef>[];
  for (final group in WebApi.categories) {
    final gender = '${group['id']}';
    for (final child in (group['children'] as List).cast<Map>()) {
      out.add(CategoryDef(id: '${child['id']}', name: '${child['name']}', gender: gender));
    }
  }
  return out;
}

class DiscoverResult {
  const DiscoverResult({required this.books, required this.hasMore});

  final List<Book> books;
  final bool hasMore;
}

class DiscoverRepository {
  DiscoverRepository._();

  static final DiscoverRepository instance = DiscoverRepository._();

  static const int _pageSize = 30;

  /// 取一个榜单（可选分类）某一页
  Future<DiscoverResult> load({
    required String boardId,
    CategoryDef? category,
    int page = 0,
  }) async {
    // 选了分类：按分类排行取，完本榜过滤完结
    if (category != null) {
      final mold = boardId == 'new' ? '1' : '2';
      final res = await WebApi.instance.categoryRanking('${category.gender}_${mold}_${category.id}', page);
      if (boardId == 'finish') {
        final finished = res.books.where((b) => b.status == '已完结').toList();
        return DiscoverResult(books: finished, hasMore: res.hasMore);
      }
      return DiscoverResult(books: res.books, hasMore: res.hasMore);
    }

    // 「全部」：走 App 书城榜单
    switch (boardId) {
      case 'finish':
        return DiscoverResult(books: await WebApi.instance.rankBoard('finish'), hasMore: false);
      case 'top':
        return DiscoverResult(books: await WebApi.instance.rankBoard('top'), hasMore: false);
      case 'new':
        // 新书没有单独的「全部」榜，用男频新上 + 女频新上合并
        final lists = await Future.wait([
          WebApi.instance.rankBoard('male_new'),
          WebApi.instance.rankBoard('female_new'),
        ]);
        final seen = <String>{};
        final merged = <Book>[];
        for (final list in lists) {
          for (final book in list) {
            if (seen.add(book.id)) merged.add(book);
          }
        }
        return DiscoverResult(books: merged, hasMore: false);
      case 'recommend':
      default:
        return DiscoverResult(books: await WebApi.instance.rankBoard('recommend'), hasMore: false);
    }
  }

  /// 搜索热词（番茄热搜榜）
  Future<List<String>> hotWords() async {
    try {
      return await AppApi.instance.hotSearchWords();
    } catch (_) {
      return const [];
    }
  }

  int get pageSize => _pageSize;
}
