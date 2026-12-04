/// 书架分组字段：确保 group_id / group_name 能随 BookshelfItem 持久化往返。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:fanhong/data/models/book.dart';
import 'package:fanhong/data/models/library.dart';

void main() {
  test('分组字段序列化往返保留', () {
    final item = BookshelfItem(
      book: Book(id: 'b1', title: '测试书', author: '作者'),
      addedAt: '2026-01-01T00:00:00Z',
      updatedAt: '2026-01-02T00:00:00Z',
      groupId: '7398353407058838066',
      groupName: '看完',
    );
    final restored = BookshelfItem.fromJson(item.toJson());
    expect(restored.groupId, '7398353407058838066');
    expect(restored.groupName, '看完');
  });

  test('无分组的书序列化后保持空串', () {
    final item = BookshelfItem(
      book: Book(id: 'b2', title: '无分组'),
      addedAt: '2026-01-01T00:00:00Z',
      updatedAt: '2026-01-01T00:00:00Z',
    );
    final json = item.toJson();
    expect(json.containsKey('groupId'), isFalse);
    expect(json.containsKey('groupName'), isFalse);
    final restored = BookshelfItem.fromJson(json);
    expect(restored.groupId, '');
    expect(restored.groupName, '');
  });

  test('旧缓存（无分组字段）能兼容读取', () {
    final restored = BookshelfItem.fromJson({
      'book': Book(id: 'b3', title: '旧书').toJson(),
      'addedAt': '2026-01-01T00:00:00Z',
      'updatedAt': '2026-01-01T00:00:00Z',
    });
    expect(restored.groupId, '');
    expect(restored.groupName, '');
  });
}
