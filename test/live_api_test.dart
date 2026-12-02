/// 真实接口连通性检查（默认跳过）。
///
/// 会向番茄服务器发请求，因此不放进常规测试；需要时手动运行：
///
/// ```bash
/// FANQIE_LIVE=1 flutter test test/live_api_test.dart
/// ```
///
/// 覆盖：设备注册 → 目录 → 正文批量接口 → 正文解析。任一环失败都会打印原因。
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fanqie_story/core/storage/paths.dart';
import 'package:fanqie_story/data/models/book.dart';
import 'package:fanqie_story/data/repositories/chapter_repository.dart';
import 'package:fanqie_story/data/sources/fanqie/app_api.dart';
import 'package:fanqie_story/data/sources/fanqie/web_api.dart';

void main() {
  final live = Platform.environment['FANQIE_LIVE'] == '1';

  test('真实接口：搜索 → 目录 → 正文 → 解析', () async {
    final dir = await Directory.systemTemp.createTemp('fanqie_live_');
    await AppPaths.forTesting(dir);

    // 复用本机已注册的设备，省一次注册（没有也能自己注册）
    final saved = Platform.environment['FANQIE_DEVICE_JSON'];
    if (saved != null && File(saved).existsSync()) {
      await File(saved).copy('${dir.path}${Platform.pathSeparator}data${Platform.pathSeparator}device.json');
    }

    var books = <Book>[];
    try {
      books = await AppApi.instance.searchBooks('三体');
    } catch (e) {
      // App 搜索不可用时退回网页
      print('App 搜索失败，改用网页搜索：$e');
    }
    final list = books.isEmpty ? await WebApi.instance.search('三体') : books;
    expect(list, isNotEmpty, reason: '搜索结果为空，检查网络或代理');
    final book = list.first;
    print('搜索命中：《${book.title}》 id=${book.id}');

    var chapters = await WebApi.instance.getChapters('${book.id}');
    expect(chapters, isNotEmpty, reason: '目录为空');
    print('目录 ${chapters.length} 章，第一章：${chapters.first.title}');

    ChapterRepository.instance.registerBook('${book.id}', chapters.map((e) => e.id).toList());
    // 从前面几章里挑一章能读到正文的（第一章可能是卷首/公告）
    Object? lastError;
    for (final ch in chapters.take(3)) {
      try {
        final content = await ChapterRepository.instance.get(ch.id);
        if (content.content.trim().length > 50) {
          print('正文 OK：${ch.title}，${content.content.length} 字，${content.paraIdx.length} 段');
          expect(content.content, isNotEmpty);
          expect(content.paraIdx.length, greaterThan(0));
          lastError = null;
          break;
        }
      } catch (e) {
        lastError = e;
      }
    }
    expect(lastError, isNull, reason: '前三章都没取到正文：$lastError');

    await dir.delete(recursive: true);
  }, skip: live ? false : '设置 FANQIE_LIVE=1 后运行，需联网');
}
