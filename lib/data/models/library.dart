/// 书架条目、书签、阅读设置、离线任务等本地模型。
library;

import 'book.dart';

class BookshelfItem {
  BookshelfItem({
    required this.book,
    this.lastReadChapterId = '',
    this.lastReadChapterTitle = '',
    this.lastReadParaIndex,
    this.progress = 0,
    required this.addedAt,
    required this.updatedAt,
    this.groupId = '',
    this.groupName = '',
  });

  final Book book;
  String lastReadChapterId;
  String lastReadChapterTitle;

  /// 章内读到第几段（正文行序号），只存本地，不同步云端
  int? lastReadParaIndex;
  double progress;
  final String addedAt;
  String updatedAt;

  /// 番茄云书架的分组（group_id / group_name），无分组时为空串
  String groupId;
  String groupName;

  Map<String, dynamic> toJson() => {
        'book': book.toJson(),
        'lastReadChapterId': lastReadChapterId,
        'lastReadChapterTitle': lastReadChapterTitle,
        if (lastReadParaIndex != null) 'lastReadParaIndex': lastReadParaIndex,
        'progress': progress,
        'addedAt': addedAt,
        'updatedAt': updatedAt,
        if (groupId.isNotEmpty) 'groupId': groupId,
        if (groupName.isNotEmpty) 'groupName': groupName,
      };

  factory BookshelfItem.fromJson(Map<String, dynamic> json) => BookshelfItem(
        book: Book.fromJson(Map<String, dynamic>.from(json['book'] as Map? ?? const {})),
        lastReadChapterId: '${json['lastReadChapterId'] ?? ''}',
        lastReadChapterTitle: '${json['lastReadChapterTitle'] ?? ''}',
        lastReadParaIndex: (json['lastReadParaIndex'] is num) ? (json['lastReadParaIndex'] as num).toInt() : null,
        progress: (json['progress'] is num) ? (json['progress'] as num).toDouble() : 0,
        addedAt: '${json['addedAt'] ?? ''}',
        updatedAt: '${json['updatedAt'] ?? ''}',
        groupId: '${json['groupId'] ?? ''}',
        groupName: '${json['groupName'] ?? ''}',
      );
}

/// 书签：记到某章某一段（原始行号），只存本地
class Bookmark {
  Bookmark({
    required this.chapterId,
    required this.chapterTitle,
    required this.para,
    this.excerpt = '',
    required this.createdAt,
  });

  final String chapterId;
  final String chapterTitle;
  final int para;
  final String excerpt;
  final int createdAt;

  Map<String, dynamic> toJson() => {
        'chapterId': chapterId,
        'chapterTitle': chapterTitle,
        'para': para,
        'excerpt': excerpt,
        'createdAt': createdAt,
      };

  factory Bookmark.fromJson(Map<String, dynamic> json) => Bookmark(
        chapterId: '${json['chapterId'] ?? ''}',
        chapterTitle: '${json['chapterTitle'] ?? ''}',
        para: (json['para'] is num) ? (json['para'] as num).toInt() : 0,
        excerpt: '${json['excerpt'] ?? ''}',
        createdAt: (json['createdAt'] is num) ? (json['createdAt'] as num).toInt() : 0,
      );
}

enum ReadingMode { scroll, page }

enum ReaderThemeId { auto, ivory, paper, night }

enum ReaderFontId { serif, sans, kai }

class ReaderSettings {
  const ReaderSettings({
    this.fontSize = 18,
    this.lineHeight = 1.8,
    this.pageWidth = 720,
    this.comicWidth = 0,
    this.theme = ReaderThemeId.auto,
    this.fontFamily = ReaderFontId.serif,
    this.readingMode = ReadingMode.scroll,
    this.paraSpacing = 0.6,
    this.indent = true,
  });

  final double fontSize;
  final double lineHeight;
  final double pageWidth;

  /// 漫画版心宽度，0 表示适应屏高
  final double comicWidth;
  final ReaderThemeId theme;
  final ReaderFontId fontFamily;
  final ReadingMode readingMode;
  final double paraSpacing;
  final bool indent;

  ReaderSettings copyWith({
    double? fontSize,
    double? lineHeight,
    double? pageWidth,
    double? comicWidth,
    ReaderThemeId? theme,
    ReaderFontId? fontFamily,
    ReadingMode? readingMode,
    double? paraSpacing,
    bool? indent,
  }) {
    return ReaderSettings(
      fontSize: fontSize ?? this.fontSize,
      lineHeight: lineHeight ?? this.lineHeight,
      pageWidth: pageWidth ?? this.pageWidth,
      comicWidth: comicWidth ?? this.comicWidth,
      theme: theme ?? this.theme,
      fontFamily: fontFamily ?? this.fontFamily,
      readingMode: readingMode ?? this.readingMode,
      paraSpacing: paraSpacing ?? this.paraSpacing,
      indent: indent ?? this.indent,
    );
  }

  Map<String, dynamic> toJson() => {
        'fontSize': fontSize,
        'lineHeight': lineHeight,
        'pageWidth': pageWidth,
        'comicWidth': comicWidth,
        'theme': theme.name,
        'fontFamily': fontFamily.name,
        'readingMode': readingMode.name,
        'paraSpacing': paraSpacing,
        'indent': indent,
      };

  /// 兼容旧版本设置：非法值回落到默认值
  factory ReaderSettings.fromJson(Map<String, dynamic>? json) {
    const d = ReaderSettings();
    if (json == null) return d;
    final size = (json['fontSize'] is num) ? (json['fontSize'] as num).toDouble() : d.fontSize;
    return ReaderSettings(
      fontSize: size.clamp(14, 28).roundToDouble(),
      lineHeight: _pick([1.6, 1.8, 2.1], json['lineHeight'], d.lineHeight),
      pageWidth: _pick([600.0, 720.0, 900.0], json['pageWidth'], d.pageWidth),
      comicWidth: _pick([0.0, 480.0, 600.0, 720.0], json['comicWidth'], d.comicWidth),
      theme: _enumOf(ReaderThemeId.values, json['theme'], d.theme),
      fontFamily: _enumOf(ReaderFontId.values, json['fontFamily'], d.fontFamily),
      readingMode: _enumOf(ReadingMode.values, json['readingMode'], d.readingMode),
      paraSpacing: _pick([0.3, 0.6, 1.0], json['paraSpacing'], d.paraSpacing),
      indent: json['indent'] is bool ? json['indent'] as bool : d.indent,
    );
  }

  static double _pick(List<double> allowed, Object? v, double fallback) {
    final n = (v is num) ? v.toDouble() : null;
    return (n != null && allowed.contains(n)) ? n : fallback;
  }

  static T _enumOf<T extends Enum>(List<T> values, Object? v, T fallback) {
    for (final e in values) {
      if (e.name == v) return e;
    }
    return fallback;
  }
}

enum OfflineState { downloading, paused, done, error }

class OfflineItem {
  OfflineItem({
    required this.bookId,
    this.title = '',
    this.author = '',
    this.cover = '',
    this.state = OfflineState.paused,
    this.total = 0,
    this.done = 0,
    this.failed = 0,
    this.error = '',
    this.updatedAt = 0,
  });

  final String bookId;
  String title;
  String author;
  String cover;
  OfflineState state;
  int total;
  int done;
  int failed;
  String error;
  int updatedAt;

  int get percent => total == 0 ? 0 : (done * 100 ~/ total).clamp(0, 100);

  Map<String, dynamic> toJson() => {
        'bookId': bookId,
        'title': title,
        'author': author,
        'cover': cover,
        'state': state.name,
        'total': total,
        'done': done,
        'failed': failed,
        'error': error,
        'updatedAt': updatedAt,
      };

  factory OfflineItem.fromJson(Map<String, dynamic> json) => OfflineItem(
        bookId: '${json['bookId'] ?? ''}',
        title: '${json['title'] ?? ''}',
        author: '${json['author'] ?? ''}',
        cover: '${json['cover'] ?? ''}',
        state: OfflineState.values.firstWhere(
          (e) => e.name == json['state'],
          orElse: () => OfflineState.paused,
        ),
        total: (json['total'] is num) ? (json['total'] as num).toInt() : 0,
        done: (json['done'] is num) ? (json['done'] as num).toInt() : 0,
        failed: (json['failed'] is num) ? (json['failed'] as num).toInt() : 0,
        error: '${json['error'] ?? ''}',
        updatedAt: (json['updatedAt'] is num) ? (json['updatedAt'] as num).toInt() : 0,
      );
}

class FqUser {
  const FqUser({required this.id, required this.name, this.avatar = '', this.isVip = false});

  final String id;
  final String name;
  final String avatar;
  final bool isVip;

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'avatar': avatar, 'isVip': isVip};

  factory FqUser.fromJson(Map<String, dynamic> json) => FqUser(
        id: '${json['id'] ?? ''}',
        name: '${json['name'] ?? '番茄用户'}',
        avatar: '${json['avatar'] ?? ''}',
        isVip: json['isVip'] == true,
      );
}

class RankBoardMeta {
  const RankBoardMeta({required this.id, required this.name, required this.desc});

  final String id;
  final String name;
  final String desc;

  factory RankBoardMeta.fromJson(Map<String, dynamic> json) => RankBoardMeta(
        id: '${json['id'] ?? ''}',
        name: '${json['name'] ?? ''}',
        desc: '${json['desc'] ?? ''}',
      );
}
