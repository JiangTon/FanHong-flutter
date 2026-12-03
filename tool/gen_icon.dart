// 从一张（最好是正方形、白底的）logo 生成三端图标。
//
//   flutter pub get
//   dart run tool/gen_icon.dart 源图.png
//
// 会覆盖：
//   windows/runner/resources/app_icon.ico        7 个尺寸，去白底带 alpha
//   macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_*.png
//   assets/icon/logo.png、logo_256.png           侧栏与界面内使用
//
// 白底会被挖成透明：先按四边泛洪填充找背景，再对紧贴背景的一圈像素做羽化，
// 这样贴到深色任务栏/程序坞上不会带白边。macOS 的内容只占 82%，
// 因为系统会加圆角遮罩，铺满会把番茄的边切掉。
import 'dart:collection';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

void main(List<String> args) {
  if (args.isEmpty) {
    stderr.writeln('用法: dart run tool/gen_icon.dart <源图路径>');
    exit(64);
  }
  final file = File(args.first);
  if (!file.existsSync()) {
    stderr.writeln('找不到文件: ${file.path}');
    exit(66);
  }

  final bytes = file.readAsBytesSync();
  final source = img.decodeImage(bytes);
  if (source == null) {
    stderr.writeln('无法解码: ${file.path}');
    exit(65);
  }
  stdout.writeln('源图 ${source.width}x${source.height}');

  final content = _trimTransparent(_removeWhiteBackground(source));
  stdout.writeln('去背景并裁剪后 ${content.width}x${content.height}');

  // Windows
  final icoSizes = [16, 24, 32, 48, 64, 128, 256];
  final icoPngs = <int, Uint8List>{};
  for (final size in icoSizes) {
    icoPngs[size] = Uint8List.fromList(img.encodePng(_toSquare(content, size, 0.96), level: 9));
  }
  File('windows/runner/resources/app_icon.ico').writeAsBytesSync(_buildIco(icoPngs));
  stdout.writeln('windows/runner/resources/app_icon.ico（${icoSizes.join("/")}）');

  // macOS
  for (final size in [16, 32, 64, 128, 256, 512, 1024]) {
    final sq = _toSquare(content, size, 0.82);
    File('macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_$size.png')
        .writeAsBytesSync(img.encodePng(sq, level: 9));
  }
  stdout.writeln('macOS 图标 16~1024');

  // 界面内使用
  Directory('assets/icon').createSync(recursive: true);
  File('assets/icon/logo.png').writeAsBytesSync(img.encodePng(_toSquare(content, 512, 0.96), level: 9));
  File('assets/icon/logo_256.png').writeAsBytesSync(img.encodePng(_toSquare(content, 256, 0.96), level: 9));
  stdout.writeln('assets/icon/logo.png、logo_256.png');
}

img.Image _removeWhiteBackground(img.Image src) {
  final w = src.width;
  final h = src.height;
  final bg = List.generate(h, (_) => List<bool>.filled(w, false));
  final queue = Queue<List<int>>();

  bool white(int x, int y) {
    final p = src.getPixel(x, y);
    return p.r > 232 && p.g > 232 && p.b > 232;
  }

  void push(int x, int y) {
    if (x < 0 || y < 0 || x >= w || y >= h) return;
    if (bg[y][x] || !white(x, y)) return;
    bg[y][x] = true;
    queue.add([x, y]);
  }

  for (var x = 0; x < w; x++) {
    push(x, 0);
    push(x, h - 1);
  }
  for (var y = 0; y < h; y++) {
    push(0, y);
    push(w - 1, y);
  }
  while (queue.isNotEmpty) {
    final p = queue.removeFirst();
    push(p[0] + 1, p[1]);
    push(p[0] - 1, p[1]);
    push(p[0], p[1] + 1);
    push(p[0], p[1] - 1);
  }

  final out = img.Image(width: w, height: h, numChannels: 4);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final p = src.getPixel(x, y);
      if (bg[y][x]) {
        out.setPixelRgba(x, y, p.r.toInt(), p.g.toInt(), p.b.toInt(), 0);
        continue;
      }
      var alpha = 255.0;
      var nearBg = false;
      for (final d in const [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
        final nx = x + d[0];
        final ny = y + d[1];
        if (nx < 0 || ny < 0 || nx >= w || ny >= h) continue;
        if (bg[ny][nx]) {
          nearBg = true;
          break;
        }
      }
      if (nearBg) {
        final lightness = math.min(math.min(p.r, p.g), p.b) / 255.0;
        alpha = 255 * (1.0 - ((lightness - 0.82) / 0.18).clamp(0.0, 1.0));
        alpha = math.max(alpha, 60);
      }
      out.setPixelRgba(x, y, p.r.toInt(), p.g.toInt(), p.b.toInt(), alpha.round());
    }
  }
  return out;
}

img.Image _trimTransparent(img.Image src) {
  var left = src.width, top = src.height, right = 0, bottom = 0;
  for (var y = 0; y < src.height; y++) {
    for (var x = 0; x < src.width; x++) {
      if (src.getPixel(x, y).a > 8) {
        if (x < left) left = x;
        if (x > right) right = x;
        if (y < top) top = y;
        if (y > bottom) bottom = y;
      }
    }
  }
  if (right <= left || bottom <= top) return src;
  return img.copyCrop(src, x: left, y: top, width: right - left + 1, height: bottom - top + 1);
}

img.Image _toSquare(img.Image content, int size, double fill) {
  final canvas = img.Image(width: size, height: size, numChannels: 4);
  final target = (size * fill).round();
  final scale = target / math.max(content.width, content.height);
  final w = math.max(1, (content.width * scale).round());
  final h = math.max(1, (content.height * scale).round());
  final resized = img.copyResize(content, width: w, height: h, interpolation: img.Interpolation.cubic);
  img.compositeImage(canvas, resized, dstX: (size - w) ~/ 2, dstY: (size - h) ~/ 2);
  return canvas;
}

/// ICO 容器：ICONDIR + 每个尺寸的目录项 + 各自的 PNG 数据。
/// Vista 之后的 Windows 支持条目里直接放 PNG。
List<int> _buildIco(Map<int, Uint8List> pngs) {
  final sizes = pngs.keys.toList()..sort();
  final out = BytesBuilder();
  out.add([0, 0, 1, 0, sizes.length & 0xff, (sizes.length >> 8) & 0xff]);

  var offset = 6 + 16 * sizes.length;
  for (final size in sizes) {
    final data = pngs[size]!;
    final dim = size >= 256 ? 0 : size;
    out.add([dim, dim, 0, 0, 1, 0, 32, 0]);
    out.add([
      data.length & 0xff,
      (data.length >> 8) & 0xff,
      (data.length >> 16) & 0xff,
      (data.length >> 24) & 0xff,
    ]);
    out.add([
      offset & 0xff,
      (offset >> 8) & 0xff,
      (offset >> 16) & 0xff,
      (offset >> 24) & 0xff,
    ]);
    offset += data.length;
  }
  for (final size in sizes) {
    out.add(pngs[size]!);
  }
  return out.toBytes();
}
