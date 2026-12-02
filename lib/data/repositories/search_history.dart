/// 搜索历史：本地记录最近搜过的词，最多 12 条。
library;

import '../../core/storage/json_store.dart';
import '../../core/storage/paths.dart';

class SearchHistory {
  SearchHistory._();

  static const int _max = 12;

  static String get _file => AppPaths.instance.dataFile('search_history.json');

  static Future<List<String>> load() async {
    final data = await JsonStore.read(_file, fallback: const []);
    if (data is! List) return [];
    return data.map((e) => '$e').where((e) => e.isNotEmpty).toList();
  }

  static Future<List<String>> add(String word) async {
    final list = await load();
    list.remove(word);
    list.insert(0, word);
    final trimmed = list.take(_max).toList();
    await JsonStore.write(_file, trimmed);
    return trimmed;
  }

  static Future<void> clear() => JsonStore.write(_file, const <String>[]);
}
