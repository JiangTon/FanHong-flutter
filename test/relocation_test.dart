import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fanqie_story/core/storage/data_location.dart';
import 'package:fanqie_story/core/storage/paths.dart';
import 'package:fanqie_story/core/storage/relocation.dart';

void main() {
  late Directory source;
  late Directory target;

  setUp(() async {
    source = await Directory.systemTemp.createTemp('fanqie_src_');
    target = await Directory.systemTemp.createTemp('fanqie_dst_');
    await AppPaths.forTesting(source);
  });

  tearDown(() async {
    for (final dir in [source, target]) {
      if (await dir.exists()) {
        try {
          await dir.delete(recursive: true);
        } catch (_) {}
      }
    }
  });

  Future<void> seed() async {
    final paths = AppPaths.instance;
    await File(paths.dataFile('bookshelf.json')).writeAsString('{"items":[1,2]}');
    await File(paths.dataFile('settings.json')).writeAsString('{"theme":"light"}');
    await File('${paths.chapterCacheDir.path}${Platform.pathSeparator}abc.json')
        .writeAsString('{"content":"正文"}');
    final offline = paths.offlineDir('book1');
    await offline.create(recursive: true);
    await File('${offline.path}${Platform.pathSeparator}catalog.json').writeAsString('{"chapters":[]}');
    await File('${paths.exportsDir.path}${Platform.pathSeparator}a.txt').writeAsString('导出内容');
    await File('${paths.importsDir.path}${Platform.pathSeparator}b.txt').writeAsString('导入内容');
  }

  test('统计只算会搬走的目录', () async {
    await seed();
    final size = await DataRelocation.measure();
    expect(size.files, 6);
    expect(size.bytes, greaterThan(0));
    expect(size.readable, isNotEmpty);
  });

  test('迁移会复制全部数据并记录新位置', () async {
    await seed();
    final before = await DataRelocation.measure();
    var last = 0;
    final result = await DataRelocation.relocate(
      target.path,
      onProgress: (done, total) {
        expect(done, greaterThanOrEqualTo(last));
        last = done;
        expect(total, before.files);
      },
    );

    expect(result.copied, before.files);
    expect(result.skipped, 0);
    expect(last, before.files);

    // 目标里文件齐全，内容一致
    final copied = File('${target.path}${Platform.pathSeparator}data'
        '${Platform.pathSeparator}bookshelf.json');
    expect(await copied.exists(), isTrue);
    expect(await copied.readAsString(), '{"items":[1,2]}');
    expect(
      await File('${target.path}${Platform.pathSeparator}offline'
              '${Platform.pathSeparator}book1${Platform.pathSeparator}catalog.json')
          .exists(),
      isTrue,
    );

    // 源目录原样保留
    expect(await File(AppPaths.instance.dataFile('bookshelf.json')).exists(), isTrue);

    // location.json 指向新目录
    expect(await DataLocation.readRoot(), target.path);
  });

  test('重试时跳过已复制且大小相同的文件', () async {
    await seed();
    await DataRelocation.relocate(target.path);
    // 第二次迁移到同一目标：文件已存在，应全部跳过
    final again = await DataRelocation.relocate(target.path);
    expect(again.copied, 0);
    expect(again.skipped, greaterThan(0));
  });

  test('拒绝相同目录、子目录与上级目录', () async {
    await seed();
    expect(
      () => DataRelocation.validate(source.path),
      throwsA(isA<RelocationException>()),
    );

    final child = Directory('${source.path}${Platform.pathSeparator}inner');
    await child.create(recursive: true);
    expect(
      () => DataRelocation.validate(child.path),
      throwsA(isA<RelocationException>()),
    );

    // 源在目标里面
    final outer = await Directory.systemTemp.createTemp('fanqie_outer_');
    final nested = Directory('${outer.path}${Platform.pathSeparator}nested');
    await nested.create(recursive: true);
    await AppPaths.forTesting(nested);
    expect(
      () => DataRelocation.validate(outer.path),
      throwsA(isA<RelocationException>()),
    );
    try {
      await outer.delete(recursive: true);
    } catch (_) {}
  });

  test('恢复默认目录只清记录，不动数据', () async {
    await seed();
    await DataRelocation.relocate(target.path);
    expect(await DataLocation.readRoot(), isNotNull);

    await DataRelocation.resetToDefault();
    expect(await DataLocation.readRoot(), isNull);
    // 目标目录里的数据还在
    expect(
      await File('${target.path}${Platform.pathSeparator}data'
              '${Platform.pathSeparator}settings.json')
          .exists(),
      isTrue,
    );
  });

  test('目标里已有数据时能识别出来', () async {
    await seed();
    expect(await DataRelocation.hasExistingData(target.path), isFalse);
    await Directory('${target.path}${Platform.pathSeparator}data').create(recursive: true);
    await File('${target.path}${Platform.pathSeparator}data'
            '${Platform.pathSeparator}old.json')
        .writeAsString('{}');
    expect(await DataRelocation.hasExistingData(target.path), isTrue);
  });
}
