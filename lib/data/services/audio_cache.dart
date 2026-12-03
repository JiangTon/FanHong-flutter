/// 听书音频的本地缓存：下载 → 解密 → 落盘，返回可交给播放器的文件。
///
/// 番茄下发的音源是 CENC 加密的 MP4，系统播放器不能直接读，
/// 所以这里把整章下载下来、按 `encryption_key` 解好，缓存成 `<vid>.m4a`。
/// 同一章重复听不会再下载（音源地址 24 小时有效，但文件本身可以直接复用）。
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as c;

import '../../core/net/http.dart';
import '../../core/storage/paths.dart';
import '../models/audio.dart';
import 'cenc.dart';

class AudioClipCache {
  AudioClipCache._();

  static final AudioClipCache instance = AudioClipCache._();

  Directory get _dir =>
      Directory('${AppPaths.instance.cacheDir.path}${Platform.pathSeparator}audio');

  /// 缓存文件（不解密时的原始响应体另存 .src，方便排查）
  File _file(String key) => File('${_dir.path}${Platform.pathSeparator}$key.m4a');

  String _keyOf(AudioTrack track) {
    // 音源地址每天变，用去掉查询串的路径做键，同一章不同音色也能区分
    final seed = track.url.split('?').first;
    return c.md5.convert(seed.codeUnits).toString();
  }

  /// 准备好可播放的文件；失败抛异常（消息可直接展示）
  Future<File> prepare(
    AudioTrack track, {
    void Function(int received, int total)? onProgress,
  }) async {
    if (!track.playable) throw StateError('这首歌没有拿到音源地址');
    final file = _file(_keyOf(track));
    if (file.existsSync() && file.lengthSync() > 1024) return file;

    await _dir.create(recursive: true);

    final res = await HttpReq.get(track.url)
        .withHeaders({'User-Agent': 'com.dragon.read', 'Accept': '*/*'})
        .send();
    if (res.bytes.isEmpty) throw StateError('音频下载失败（空响应）');
    onProgress?.call(res.bytes.length, res.bytes.length);

    Uint8List bytes = Uint8List.fromList(res.bytes);
    if (track.isEncrypted) {
      final key = track.key;
      if (key == null) throw StateError('这一章的音频已加密，但没拿到解密密钥');
      try {
        bytes = decryptCenc(bytes, key).data;
      } on CencError catch (e) {
        throw StateError('音频解密失败：${e.message}');
      }
    }

    // 先写临时文件再改名，避免中断后留下半个文件被当成缓存
    final tmp = File('${file.path}.part');
    await tmp.writeAsBytes(bytes, flush: true);
    if (file.existsSync()) await file.delete();
    await tmp.rename(file.path);
    return file;
  }

  /// 清掉某章缓存（换音色或解码失败时用）
  Future<void> evict(AudioTrack track) async {
    final file = _file(_keyOf(track));
    if (file.existsSync()) await file.delete();
  }

  /// 缓存占用（设置页展示用）
  Future<int> size() async {
    if (!_dir.existsSync()) return 0;
    var total = 0;
    await for (final e in _dir.list()) {
      if (e is File) total += await e.length();
    }
    return total;
  }

  Future<void> clear() async {
    if (_dir.existsSync()) await _dir.delete(recursive: true);
  }
}
