/// 书籍、章节与正文的数据模型。
library;

class Book {
  const Book({
    required this.id,
    required this.title,
    this.author = '',
    this.cover = '',
    this.description = '',
    this.category = '',
    this.wordCount = 0,
    this.status = '连载中',
    this.latestChapter = '',
    this.readCount,
  });

  final String id;
  final String title;
  final String author;
  final String cover;
  final String description;
  final String category;
  final int wordCount;
  final String status;
  final String latestChapter;

  /// App 榜单里的「xx 人在读」原始数，网页接口没有
  final int? readCount;

  bool get finished => status == '已完结';

  Book copyWith({
    String? title,
    String? author,
    String? cover,
    String? description,
    String? category,
    int? wordCount,
    String? status,
    String? latestChapter,
  }) {
    return Book(
      id: id,
      title: title ?? this.title,
      author: author ?? this.author,
      cover: cover ?? this.cover,
      description: description ?? this.description,
      category: category ?? this.category,
      wordCount: wordCount ?? this.wordCount,
      status: status ?? this.status,
      latestChapter: latestChapter ?? this.latestChapter,
      readCount: readCount,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'author': author,
        'cover': cover,
        'description': description,
        'category': category,
        'wordCount': wordCount,
        'status': status,
        'latestChapter': latestChapter,
        if (readCount != null) 'readCount': readCount,
      };

  factory Book.fromJson(Map<String, dynamic> json) => Book(
        id: '${json['id'] ?? ''}',
        title: '${json['title'] ?? ''}',
        author: '${json['author'] ?? ''}',
        cover: '${json['cover'] ?? ''}',
        description: '${json['description'] ?? ''}',
        category: '${json['category'] ?? ''}',
        wordCount: (json['wordCount'] is num) ? (json['wordCount'] as num).toInt() : 0,
        status: '${json['status'] ?? '连载中'}',
        latestChapter: '${json['latestChapter'] ?? ''}',
        readCount: (json['readCount'] is num) ? (json['readCount'] as num).toInt() : null,
      );
}

class Chapter {
  const Chapter({
    required this.id,
    required this.title,
    required this.bookId,
    required this.index,
    this.isVip = false,
  });

  final String id;
  final String title;
  final String bookId;
  final int index;
  final bool isVip;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'bookId': bookId,
        'index': index,
        'isVip': isVip,
      };

  factory Chapter.fromJson(Map<String, dynamic> json) => Chapter(
        id: '${json['id'] ?? ''}',
        title: '${json['title'] ?? ''}',
        bookId: '${json['bookId'] ?? ''}',
        index: (json['index'] is num) ? (json['index'] as num).toInt() : 0,
        isVip: json['isVip'] == true,
      );
}

/// 漫画的一格图片；宽高用来在图片到达前占好位置
class ComicImage {
  const ComicImage({required this.url, this.width = 0, this.height = 0});

  final String url;
  final int width;
  final int height;

  Map<String, dynamic> toJson() => {'url': url, 'width': width, 'height': height};

  factory ComicImage.fromJson(Map<String, dynamic> json) => ComicImage(
        url: '${json['url'] ?? ''}',
        width: (json['width'] is num) ? (json['width'] as num).toInt() : 0,
        height: (json['height'] is num) ? (json['height'] as num).toInt() : 0,
      );
}

/// 章节正文：paraIdx 与正文行一一对应，是段评用的段落序号；漫画没有文字，只有 images
class ChapterContent {
  const ChapterContent({
    this.content = '',
    this.fontCss = '',
    this.paraIdx = const [],
    this.images = const [],
  });

  final String content;
  final String fontCss;
  final List<int> paraIdx;
  final List<ComicImage> images;

  bool get isEmpty => content.isEmpty && images.isEmpty;

  Map<String, dynamic> toJson() => {
        'content': content,
        if (paraIdx.isNotEmpty) 'paraIdx': paraIdx,
        if (images.isNotEmpty) 'images': images.map((e) => e.toJson()).toList(),
      };

  factory ChapterContent.fromJson(Map<String, dynamic> json) => ChapterContent(
        content: '${json['content'] ?? ''}',
        fontCss: '${json['fontCss'] ?? ''}',
        paraIdx: (json['paraIdx'] as List?)?.map((e) => (e as num).toInt()).toList() ?? const [],
        images: (json['images'] as List?)
                ?.whereType<Map>()
                .map((e) => ComicImage.fromJson(Map<String, dynamic>.from(e)))
                .toList() ??
            const [],
      );
}

/// 正文按行拆段：trim 掉首尾空白，丢掉空行；line 是原始行号，段评按它对应
List<({String text, int line})> splitParagraphs(String content) {
  final out = <({String text, int line})>[];
  final lines = content.split('\n');
  for (var i = 0; i < lines.length; i++) {
    final t = lines[i].trim();
    if (t.isNotEmpty) out.add((text: t, line: i));
  }
  return out;
}
