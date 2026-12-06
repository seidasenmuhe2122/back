import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';

class FirebaseArticleSummary {
  const FirebaseArticleSummary({
    required this.id,
    required this.title,
    required this.slug,
    required this.summary,
    required this.categoryName,
    required this.status,
    required this.viewsCount,
    required this.readTimeMinutes,
    required this.imageUrl,
    required this.publishedAt,
    this.publisherName,
    this.authorName,
  });

  final String id;
  final String title;
  final String slug;
  final String summary;
  final String categoryName;
  final String status;
  final int viewsCount;
  final int readTimeMinutes;
  final String? imageUrl;
  final DateTime? publishedAt;
  final String? publisherName;
  final String? authorName;

  static String _plainText(String value) {
    return value
        .replaceAll(
          RegExp(r'<br\s*/?>|</p>|</div>|</h[1-6]>', caseSensitive: false),
          '\n',
        )
        .replaceAll(RegExp(r'<[^>]*>'), ' ')
        .replaceAllMapped(
          RegExp(r'&nbsp;|&amp;|&lt;|&gt;|&quot;|&#39;'),
          (match) => const {
            '&nbsp;': ' ',
            '&amp;': '&',
            '&lt;': '<',
            '&gt;': '>',
            '&quot;': '"',
            '&#39;': "'",
          }[match[0]]!,
        )
        .replaceAll(RegExp(r'[ \t]+'), ' ')
        .replaceAll(RegExp(r' *\n *'), '\n')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
  }

  static DateTime? _dateTime(Object? value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    if (value is String) return DateTime.tryParse(value);
    if (value is int) {
      return DateTime.fromMillisecondsSinceEpoch(value, isUtc: true);
    }
    return null;
  }

  factory FirebaseArticleSummary.fromMap(Map<String, dynamic> data) {
    final rawId = data['id'] ?? data['articleId'] ?? data['slug'] ?? '0';
    final summaryValue = data['summary'] ?? data['content'] ?? '';
    final categoryName =
        data['categoryName'] ??
        data['category_name'] ??
        data['category'] ??
        'General';
    final publishedAtValue =
        data['publishedAt'] ??
        data['published_at'] ??
        data['updatedAt'] ??
        data['updated_at'] ??
        data['createdAt'] ??
        data['created_at'];

    return FirebaseArticleSummary(
      id: rawId.toString(),
      title: (data['title'] ?? 'Untitled article').toString(),
      slug: (data['slug'] ?? '').toString(),
      summary: _plainText(summaryValue.toString())
          .replaceAll(RegExp(r'\s+'), ' '),
      categoryName: categoryName.toString(),
      status: (data['status'] ?? 'published').toString(),
      viewsCount: data['viewsCount'] is int
          ? data['viewsCount'] as int
          : int.tryParse('${data['viewsCount']}') ?? 0,
      readTimeMinutes: data['readTimeMinutes'] is int
          ? data['readTimeMinutes'] as int
          : int.tryParse('${data['readTimeMinutes']}') ?? 0,
      imageUrl: _imageUrl(data),
      publishedAt: _dateTime(publishedAtValue),
      publisherName:
          _optionalName(data['publisher']) ?? _optionalName(data['source']),
      authorName:
          _optionalName(data['authorName']) ??
          _optionalName(data['author_name']),
    );
  }

  static String? _optionalString(Object? value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static String? _optionalName(Object? value) {
    if (value is Map) {
      value = value['name'] ?? value['displayName'] ?? value['username'];
    }
    return _optionalString(value);
  }

  static String? _firstOptionalString(List<Object?> values) {
    for (final value in values) {
      final string = _optionalString(value);
      if (string != null) return string;
    }
    return null;
  }

  static String? _imageUrl(Map<String, dynamic> data) {
    final contentType = _optionalString(data['imageContentType']);
    final articleId = (data['id'] ?? data['articleId'])?.toString();
    if (contentType != null &&
        const {'image/jpeg', 'image/png', 'image/webp'}.contains(contentType) &&
        articleId != null &&
        RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(articleId)) {
      final updatedAt = _dateTime(data['imageUpdatedAt']);
      return 'firestore://news/$articleId/images/cover'
          '${updatedAt == null ? '' : '?v=${updatedAt.microsecondsSinceEpoch}'}';
    }

    return _firstOptionalString([
      data['imageUrl'],
      data['image_url'],
      data['cover_image'],
    ]);
  }
}

class FirebaseArticleDetail {
  const FirebaseArticleDetail({
    required this.id,
    required this.title,
    required this.slug,
    required this.summary,
    required this.content,
    required this.categoryName,
    required this.viewsCount,
    required this.readTimeMinutes,
    required this.imageUrl,
    required this.publishedAt,
    this.publisherName,
    this.authorName,
  });

  final String id;
  final String title;
  final String slug;
  final String summary;
  final String content;
  final String categoryName;
  final int viewsCount;
  final int readTimeMinutes;
  final String? imageUrl;
  final DateTime? publishedAt;
  final String? publisherName;
  final String? authorName;

  List<String> get paragraphs => content
      .split(RegExp(r'\n+'))
      .map((paragraph) => paragraph.trim())
      .where((paragraph) => paragraph.isNotEmpty)
      .toList(growable: false);

  factory FirebaseArticleDetail.fromMap(Map<String, dynamic> data) {
    final summary = FirebaseArticleSummary._plainText(
      (data['summary'] ?? '').toString(),
    );
    final rawContent = (data['content'] ?? '').toString();
    return FirebaseArticleDetail(
      id: (data['id'] ?? data['articleId'] ?? data['slug'] ?? '').toString(),
      title: (data['title'] ?? 'Untitled article').toString(),
      slug: (data['slug'] ?? '').toString(),
      summary: summary.replaceAll(RegExp(r'\s+'), ' '),
      content: rawContent.isEmpty
          ? summary
          : FirebaseArticleSummary._plainText(rawContent),
      categoryName:
          (data['categoryName'] ??
                  data['category_name'] ??
                  data['category'] ??
                  'General')
              .toString(),
      viewsCount: data['viewsCount'] is int
          ? data['viewsCount'] as int
          : int.tryParse('${data['viewsCount']}') ?? 0,
      readTimeMinutes: data['readTimeMinutes'] is int
          ? data['readTimeMinutes'] as int
          : int.tryParse('${data['readTimeMinutes']}') ?? 0,
      imageUrl: FirebaseArticleSummary._imageUrl(data),
      publishedAt: FirebaseArticleSummary._dateTime(
        data['publishedAt'] ??
            data['published_at'] ??
            data['updatedAt'] ??
            data['updated_at'] ??
            data['createdAt'] ??
            data['created_at'],
      ),
      publisherName:
          FirebaseArticleSummary._optionalName(data['publisher']) ??
          FirebaseArticleSummary._optionalName(data['source']),
      authorName:
          FirebaseArticleSummary._optionalName(data['authorName']) ??
          FirebaseArticleSummary._optionalName(data['author_name']),
    );
  }
}

class FirebaseCategory {
  const FirebaseCategory({
    required this.id,
    required this.name,
    required this.slug,
    required this.order,
  });

  final String id;
  final String name;
  final String slug;
  final int order;

  factory FirebaseCategory.fromMap(Map<String, dynamic> data) {
    return FirebaseCategory(
      id: (data['id'] ?? data['slug'] ?? '').toString(),
      name: (data['name'] ?? 'General').toString(),
      slug: (data['slug'] ?? '').toString(),
      order: data['order'] is int ? data['order'] as int : 0,
    );
  }
}

class FirebaseArticlePage {
  const FirebaseArticlePage({
    required this.items,
    required this.hasMore,
    required this.cursor,
  });

  final List<FirebaseArticleSummary> items;
  final bool hasMore;
  final DocumentSnapshot<Map<String, dynamic>>? cursor;
}

class FirebaseContentRepository {
  FirebaseContentRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  static const String articlesCollection = 'news';
  static const String categoriesCollection = 'categories';
  static const int firestoreDocumentMaxBytes = 1 << 20;
  // Leave generous room for Firestore document field/index overhead.
  static const int maxImageBytes = 900 * 1024;

  static bool matchesSearch(FirebaseArticleSummary article, String? search) {
    final terms = _searchTerms(search);
    if (terms.isEmpty) return true;
    final searchableText = '${article.title} ${article.summary}'.toLowerCase();
    return terms.every(searchableText.contains);
  }

  static FirebaseArticleSummary normalizeArticleSummary(
    Map<String, dynamic> data,
  ) => FirebaseArticleSummary.fromMap(data);

  static FirebaseArticleDetail normalizeArticleDetail(
    Map<String, dynamic> data,
  ) => FirebaseArticleDetail.fromMap(data);

  static FirebaseCategory normalizeCategory(Map<String, dynamic> data) =>
      FirebaseCategory.fromMap(data);

  Future<List<FirebaseArticleSummary>> fetchPublishedArticles({
    String? search,
    int? categoryId,
    int limit = 20,
  }) async => (await fetchPublishedArticlesPage(
    search: search,
    categoryId: categoryId,
    limit: limit,
  )).items;

  Future<FirebaseArticlePage> fetchPublishedArticlesPage({
    String? search,
    int? categoryId,
    int limit = 20,
    DocumentSnapshot<Map<String, dynamic>>? startAfter,
  }) async {
    if (limit < 1 || limit > 100) {
      throw RangeError.range(limit, 1, 100, 'limit');
    }
    Query<Map<String, dynamic>> query = _firestore
        .collection(articlesCollection)
        .where('status', isEqualTo: 'published');

    if (categoryId != null) {
      query = query.where('categoryId', isEqualTo: categoryId);
    }

    final searchToken = _normalizeSearch(search);
    if (searchToken != null) {
      query = query.where('searchTokens', arrayContains: searchToken);
    }

    query = query.orderBy('updatedAt', descending: true).limit(limit);
    if (startAfter != null) query = query.startAfterDocument(startAfter);
    final snapshot = await query.get();

    final items = snapshot.docs.map(_summaryFromDocument).toList()
      ..removeWhere((article) => !matchesSearch(article, search));

    items.sort((a, b) {
      final aTime = a.publishedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      final bTime = b.publishedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      return bTime.compareTo(aTime);
    });
    return FirebaseArticlePage(
      items: items,
      hasMore: snapshot.docs.length == limit,
      cursor: snapshot.docs.isEmpty ? null : snapshot.docs.last,
    );
  }

  static String? _normalizeSearch(String? search) {
    final terms = _searchTerms(search);
    return terms.isEmpty ? null : terms.first;
  }

  static List<String> _searchTerms(String? search) {
    final normalized = (search ?? '')
        .toLowerCase()
        .replaceAll(RegExp(r'[^\p{L}\p{M}\p{N}]+', unicode: true), ' ')
        .trim();
    return normalized
        .split(' ')
        .where((term) => term.isNotEmpty)
        .toList(growable: false);
  }

  Future<List<FirebaseCategory>> fetchCategories() async {
    final snapshot = await _firestore
        .collection(categoriesCollection)
        .where('isActive', isEqualTo: true)
        .get();
    final categories =
        snapshot.docs
            .where((doc) => doc.data()['isActive'] != false)
            .map((doc) => normalizeCategory({...doc.data(), 'id': doc.id}))
            .toList()
          ..sort((a, b) => a.order.compareTo(b.order));
    return categories;
  }

  Future<FirebaseArticleDetail?> fetchArticleById(String articleId) async {
    final snapshot = await _firestore
        .collection(articlesCollection)
        .doc(articleId)
        .get();
    final data = snapshot.data();
    if (!snapshot.exists || data == null || data['status'] != 'published') {
      return null;
    }
    return normalizeArticleDetail({...data, 'id': snapshot.id});
  }

  FirebaseArticleSummary _summaryFromDocument(
    QueryDocumentSnapshot<Map<String, dynamic>> document,
  ) => normalizeArticleSummary({...document.data(), 'id': document.id});

  static bool isValidImageData(Uint8List bytes, String contentType) {
    if (bytes.isEmpty || bytes.length > maxImageBytes) return false;
    if (contentType == 'image/jpeg') {
      return bytes.length >= 3 &&
          bytes[0] == 0xff &&
          bytes[1] == 0xd8 &&
          bytes[2] == 0xff;
    }
    if (contentType == 'image/png') {
      const signature = [137, 80, 78, 71, 13, 10, 26, 10];
      return bytes.length >= signature.length &&
          List<int>.generate(
                signature.length,
                (index) => bytes[index],
              ).toString() ==
              signature.toString();
    }
    if (contentType == 'image/webp') {
      return bytes.length >= 12 &&
          String.fromCharCodes(bytes.sublist(0, 4)) == 'RIFF' &&
          String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP';
    }
    return false;
  }

  static String firestoreCoverImageUrl(String articleId) =>
      'firestore://news/$articleId/images/cover';

  static Uri? safeExternalImageUri(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        !uri.hasAuthority ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        !const {'http', 'https'}.contains(uri.scheme.toLowerCase()) ||
        _isLocalOrPrivateHost(uri.host.toLowerCase())) {
      return null;
    }
    return uri;
  }

  static bool _isLocalOrPrivateHost(String host) {
    if (host == 'localhost' ||
        host.endsWith('.localhost') ||
        host.endsWith('.local') ||
        host.contains(':')) {
      return true;
    }
    final octets = host.split('.');
    if (octets.length != 4 ||
        octets.any((octet) => !RegExp(r'^\d{1,3}$').hasMatch(octet))) {
      return false;
    }
    final address = octets.map(int.parse).toList(growable: false);
    if (address.any((octet) => octet > 255)) return true;
    final first = address[0], second = address[1];
    return first == 0 ||
        first == 10 ||
        first == 127 ||
        (first == 169 && second == 254) ||
        (first == 172 && second >= 16 && second <= 31) ||
        (first == 192 && second == 168) ||
        (first == 100 && second >= 64 && second <= 127);
  }

  static Uint8List? imageBytesFromFirestore(Object? value) {
    if (value is Blob) return value.bytes;
    if (value is Uint8List) return value;
    return null;
  }
}
