/// 短剧的数据模型。
///
/// 番茄的短剧在接口里和书共用一套 id：一部剧是一个 `book_id`，
/// 每一集是一个 `item_id`，单集内容解密后是一段视频模型（含 vid）。
library;

class Drama {
  const Drama({
    required this.id,
    required this.title,
    this.intro = '',
    this.cover = '',
    this.episodeCount = 0,
    this.role = '',
    this.category = '',
    this.playCount = 0,
    this.durationSeconds = 0,
    this.producer = '',
  });

  final String id;
  final String title;
  final String intro;
  final String cover;

  /// 总集数（接口给的，可能比目录里实际能取到的多）
  final int episodeCount;

  /// 主演，逗号分隔
  final String role;
  final String category;

  /// 播放量，用于列表里显示热度
  final int playCount;

  /// 全剧总时长（秒）
  final int durationSeconds;

  /// 出品方
  final String producer;

  List<String> get roles =>
      role.split(RegExp(r'[,，/、]')).map((e) => e.trim()).where((e) => e.isNotEmpty).toList();

  String get playCountText {
    if (playCount <= 0) return '';
    if (playCount >= 100000000) return '${(playCount / 100000000).toStringAsFixed(1)} 亿播放';
    if (playCount >= 10000) return '${(playCount / 10000).toStringAsFixed(1)} 万播放';
    return '$playCount 播放';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'intro': intro,
        'cover': cover,
        'episodeCount': episodeCount,
        'role': role,
        'category': category,
        'playCount': playCount,
        'durationSeconds': durationSeconds,
        'producer': producer,
      };

  factory Drama.fromJson(Map<String, dynamic> json) => Drama(
        id: '${json['id'] ?? ''}',
        title: '${json['title'] ?? ''}',
        intro: '${json['intro'] ?? ''}',
        cover: '${json['cover'] ?? ''}',
        episodeCount: num.tryParse('${json['episodeCount'] ?? 0}')?.toInt() ?? 0,
        role: '${json['role'] ?? ''}',
        category: '${json['category'] ?? ''}',
        playCount: num.tryParse('${json['playCount'] ?? 0}')?.toInt() ?? 0,
        durationSeconds: num.tryParse('${json['durationSeconds'] ?? 0}')?.toInt() ?? 0,
        producer: '${json['producer'] ?? ''}',
      );
}

class DramaEpisode {
  const DramaEpisode({
    required this.id,
    required this.title,
    required this.index,
    this.needPay = false,
  });

  final String id;
  final String title;
  final int index;
  final bool needPay;

  String get label => title.isNotEmpty ? title : '第${index + 1}集';

  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'index': index, 'needPay': needPay};

  factory DramaEpisode.fromJson(Map<String, dynamic> json) => DramaEpisode(
        id: '${json['id'] ?? ''}',
        title: '${json['title'] ?? ''}',
        index: num.tryParse('${json['index'] ?? 0}')?.toInt() ?? 0,
        needPay: json['needPay'] == true,
      );
}

/// 单集视频模型：番茄下发的是一段元数据，播放流由客户端播放器另外索取
class DramaVideo {
  const DramaVideo({
    required this.vid,
    this.rootVid = '',
    this.duration = 0,
    this.width = 0,
    this.height = 0,
    this.cover = '',
    this.md5 = '',
    this.sizes = const {},
  });

  final String vid;

  /// 源视频 id（同一段素材的原始版本）
  final String rootVid;
  final double duration;
  final int width;
  final int height;
  final String cover;
  final String md5;

  /// 清晰度 → 字节数，例如 {'1080p': 10163913}
  final Map<String, int> sizes;

  bool get isEmpty => vid.isEmpty;

  String get durationText {
    if (duration <= 0) return '';
    final total = duration.round();
    final m = total ~/ 60;
    final s = total % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  /// 最高清晰度标签，列表里显示「1080P · 9.7 MB」
  String get qualityText {
    if (sizes.isEmpty) return '';
    const order = ['ultra', '1080p', '720p', '540p', 'high', 'normal'];
    for (final key in order) {
      final bytes = sizes[key];
      if (bytes == null) continue;
      final label = switch (key) {
        'ultra' => '超清',
        '1080p' => '1080P',
        '720p' => '720P',
        '540p' => '540P',
        'high' => '高清',
        'normal' => '标清',
        _ => key,
      };
      return '$label · ${_mb(bytes)}';
    }
    return '';
  }

  static String _mb(int bytes) {
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  }
}
