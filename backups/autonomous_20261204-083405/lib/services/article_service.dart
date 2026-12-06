import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_config.dart';
import 'api_response.dart';
import 'firebase_content_repository.dart';

class ArticleSummary {
  const ArticleSummary({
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
    this.firebaseDocumentId,
    this.publisherName,
    this.authorName,
  });

  final int id;
  final String title;
  final String slug;
  final String summary;
  final String categoryName;
  final String status;
  final int viewsCount;
  final int readTimeMinutes;
  final String? imageUrl;
  final DateTime? publishedAt;
  final String? firebaseDocumentId;
  final String? publisherName;
  final String? authorName;

  bool get isBookmarkable =>
      id > 0 && (firebaseDocumentId == null || firebaseDocumentId == '$id');

  static String? _optionalName(Object? value) {
    if (value is Map) {
      value = value['name'] ?? value['displayName'] ?? value['username'];
    }
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static String? _imageUrl(Map<String, dynamic> json, {Uri? baseUri}) {
    final value = [json['image_url'], json['cover_image'], json['imageUrl']]
        .whereType<String>()
        .map((item) => item.trim())
        .firstWhere((item) => item.isNotEmpty, orElse: () => '');
    if (value.isEmpty) return null;

    final uri = Uri.tryParse(value);
    if (uri == null) return null;
    if (uri.hasAuthority) {
      if (!{'http', 'https'}.contains(uri.scheme.toLowerCase()) ||
          uri.host.isEmpty ||
          uri.userInfo.isNotEmpty) {
        return null;
      }
      return uri.toString();
    }
    if (baseUri == null ||
        !value.startsWith('/') ||
        value.startsWith('//') ||
        value.contains('\\') ||
        _containsDotPathSegment(value)) {
      return null;
    }
    return baseUri.resolveUri(uri).toString();
  }

  static bool _containsDotPathSegment(String value) {
    final path = value.split(RegExp(r'[?#]')).first;
    for (final segment in path.split('/')) {
      try {
        final decoded = Uri.decodeComponent(segment);
        if (decoded == '.' || decoded == '..') return true;
      } on FormatException {
        return true;
      }
    }
    return false;
  }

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

  factory ArticleSummary.fromJson(Map<String, dynamic> json, {Uri? baseUri}) {
    final summaryValue = json['summary'] ?? json['content'] ?? '';
    return ArticleSummary(
      id: json['id'] is int
          ? json['id'] as int
          : int.tryParse('${json['id']}') ?? 0,
      title: (json['title'] ?? 'Untitled article').toString(),
      slug: (json['slug'] ?? '').toString(),
      summary: _plainText(summaryValue.toString())
          .replaceAll(RegExp(r'\s+'), ' '),
      categoryName: (json['category_name'] ?? json['category'] ?? 'General')
          .toString(),
      status: (json['status'] ?? 'published').toString(),
      viewsCount: json['views_count'] is int
          ? json['views_count'] as int
          : int.tryParse('${json['views_count']}') ?? 0,
      readTimeMinutes: json['read_time_minutes'] is int
          ? json['read_time_minutes'] as int
          : int.tryParse('${json['read_time_minutes']}') ?? 0,
      imageUrl: _imageUrl(json, baseUri: baseUri),
      firebaseDocumentId: json['firebase_document_id']?.toString(),
      publishedAt: json['published_at'] == null
          ? null
          : DateTime.tryParse(json['published_at'].toString()),
      publisherName:
          _optionalName(json['publisher']) ?? _optionalName(json['source']),
      authorName:
          _optionalName(json['author_name']) ?? _optionalName(json['author']),
    );
  }
}

class ArticleDetail {
  const ArticleDetail({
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
    this.isOffline = false,
    this.firebaseDocumentId,
    this.publisherName,
    this.authorName,
  });

  final int id;
  final String title;
  final String slug;
  final String summary;
  final String content;
  final String categoryName;
  final int viewsCount;
  final int readTimeMinutes;
  final String? imageUrl;
  final DateTime? publishedAt;
  final bool isOffline;
  final String? firebaseDocumentId;
  final String? publisherName;
  final String? authorName;

  bool get isBookmarkable =>
      id > 0 && (firebaseDocumentId == null || firebaseDocumentId == '$id');

  List<String> get paragraphs => content
      .split(RegExp(r'\n+'))
      .map((paragraph) => paragraph.trim())
      .where((paragraph) => paragraph.isNotEmpty)
      .toList(growable: false);

  factory ArticleDetail.fromJson(
    Map<String, dynamic> json, {
    bool isOffline = false,
    Uri? baseUri,
  }) {
    final summary = ArticleSummary._plainText(
      (json['summary'] ?? '').toString(),
    );
    final rawContent = (json['content'] ?? '').toString();
    return ArticleDetail(
      id: json['id'] is int
          ? json['id'] as int
          : int.tryParse('${json['id']}') ?? 0,
      title: (json['title'] ?? 'Untitled article').toString(),
      slug: (json['slug'] ?? '').toString(),
      summary: summary.replaceAll(RegExp(r'\s+'), ' '),
      content: rawContent.isEmpty
          ? summary
          : ArticleSummary._plainText(rawContent),
      categoryName: (json['category_name'] ?? json['category'] ?? 'General')
          .toString(),
      viewsCount: json['views_count'] is int
          ? json['views_count'] as int
          : int.tryParse('${json['views_count']}') ?? 0,
      readTimeMinutes: json['read_time_minutes'] is int
          ? json['read_time_minutes'] as int
          : int.tryParse('${json['read_time_minutes']}') ?? 0,
      imageUrl: ArticleSummary._imageUrl(json, baseUri: baseUri),
      firebaseDocumentId: json['firebase_document_id']?.toString(),
      publishedAt: json['published_at'] == null
          ? null
          : DateTime.tryParse(json['published_at'].toString()),
      isOffline: isOffline,
      publisherName:
          ArticleSummary._optionalName(json['publisher']) ??
          ArticleSummary._optionalName(json['source']),
      authorName:
          ArticleSummary._optionalName(json['author_name']) ??
          ArticleSummary._optionalName(json['author']),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'slug': slug,
    'summary': summary,
    'content': content,
    'category_name': categoryName,
    'views_count': viewsCount,
    'read_time_minutes': readTimeMinutes,
    'image_url': imageUrl,
    'firebase_document_id': firebaseDocumentId,
    'published_at': publishedAt?.toIso8601String(),
    'publisher': publisherName,
    'author_name': authorName,
  };
}

class ArticleCategory {
  const ArticleCategory({
    required this.id,
    required this.name,
    required this.slug,
  });

  final int id;
  final String name;
  final String slug;

  factory ArticleCategory.fromJson(Map<String, dynamic> json) {
    return ArticleCategory(
      id: json['id'] is int
          ? json['id'] as int
          : int.tryParse('${json['id']}') ?? 0,
      name: (json['name'] ?? 'General').toString(),
      slug: (json['slug'] ?? '').toString(),
    );
  }
}

enum ArticleRequestFailure { noConnection, serviceUnavailable, requestFailed }

class ArticlePage {
  const ArticlePage({
    required this.items,
    required this.hasMore,
    this.firebasePage,
  });

  final List<ArticleSummary> items;
  final bool hasMore;
  final FirebaseArticlePage? firebasePage;
}

class ArticleRequestSequence {
  int _current = 0;
  bool _disposed = false;

  int begin() => ++_current;

  bool isCurrent(int requestId) => !_disposed && requestId == _current;

  void invalidate() {
    _current++;
  }

  void dispose() {
    _disposed = true;
    invalidate();
  }
}

class ArticleService {
  static const String _cachedArticlesKey = 'cached_articles';
  static const Duration _requestTimeout = Duration(seconds: 15);
  static final http.Client _httpClient = http.Client();

  static Future<bool> hasInternetConnection() async {
    final connectivityResult = await Connectivity().checkConnectivity();
    return !connectivityResult.contains(ConnectivityResult.none);
  }

  static ArticleRequestFailure classifyRequestFailure({
    required Object error,
    required bool hasConnection,
  }) {
    if (!hasConnection) return ArticleRequestFailure.noConnection;
    if (error is SocketException ||
        error is TimeoutException ||
        error is http.ClientException) {
      return ArticleRequestFailure.serviceUnavailable;
    }
    return ArticleRequestFailure.requestFailed;
  }

  static Future<String> _cacheKey({String? search, int? categoryId}) {
    final safeSearch = (search ?? '').trim();
    final safeCategory = categoryId?.toString() ?? 'all';
    return Future.value('${_cachedArticlesKey}_${safeCategory}_$safeSearch');
  }

  static Future<List<ArticleSummary>> getCachedArticles({
    String? search,
    int? categoryId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final key = await _cacheKey(search: search, categoryId: categoryId);
    final cached = prefs.getString(key);
    if (cached == null || cached.isEmpty) {
      return const <ArticleSummary>[];
    }

    final decoded = jsonDecode(cached);
    final List<dynamic> items = decoded is List
        ? decoded
        : decoded is Map && decoded['results'] is List
        ? decoded['results'] as List<dynamic>
        : <dynamic>[];

    return items
        .map(
          (item) =>
              ArticleSummary.fromJson(Map<String, dynamic>.from(item as Map)),
        )
        .where(
          (article) =>
              article.status.toLowerCase() == 'published' &&
              (article.id > 0 || article.firebaseDocumentId != null),
        )
        .toList();
  }

  static Future<void> cacheArticlesResponse({
    required List<ArticleSummary> articles,
    String? search,
    int? categoryId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final key = await _cacheKey(search: search, categoryId: categoryId);
    final payload = articles
        .map(
          (article) => {
            'id': article.id,
            'title': article.title,
            'slug': article.slug,
            'summary': article.summary,
            'content': article.summary,
            'category': article.categoryName,
            'category_name': article.categoryName,
            'status': article.status,
            'views_count': article.viewsCount,
            'read_time_minutes': article.readTimeMinutes,
            'image_url': article.imageUrl,
            'firebase_document_id': article.firebaseDocumentId,
            'published_at': article.publishedAt?.toIso8601String(),
            'publisher': article.publisherName,
            'author_name': article.authorName,
          },
        )
        .toList();
    await prefs.setString(key, jsonEncode(payload));
  }

  static Future<List<ArticleCategory>> fetchCategories({
    String? baseUrl,
  }) async {
    if (AppConfig.firebaseNewsEnabled && baseUrl == null) {
      final categories = await FirebaseContentRepository()
          .fetchCategories()
          .timeout(_requestTimeout);
      return categories
          .map((category) {
            final id = int.tryParse(category.id);
            if (id == null || id < 1) return null;
            return ArticleCategory(
              id: id,
              name: category.name,
              slug: category.slug,
            );
          })
          .whereType<ArticleCategory>()
          .toList(growable: false);
    }

    final url = AppConfig.apiUri('api/categories/', baseUrl: baseUrl);
    final response = await http
        .get(url, headers: {'Accept': 'application/json'})
        .timeout(_requestTimeout);

    if (response.statusCode != 200) {
      throw HttpException(
        ApiResponse.failureMessage(
          response,
          fallback: 'Failed to load categories (HTTP ${response.statusCode}).',
        ),
        uri: url,
      );
    }

    final decoded = ApiResponse.decodeJson(response, service: 'Categories');
    final List<dynamic>? items = decoded is List
        ? decoded
        : decoded is Map && decoded['results'] is List
        ? decoded['results'] as List<dynamic>
        : null;
    if (items == null || items.any((item) => item is! Map)) {
      throw const FormatException(
        'The category service returned invalid data.',
      );
    }

    return items
        .map(
          (item) =>
              ArticleCategory.fromJson(Map<String, dynamic>.from(item as Map)),
        )
        .toList();
  }

  static Future<ArticleDetail?> getCachedArticleDetail(int articleId) async {
    final prefs = await SharedPreferences.getInstance();
    final cached = prefs.getString('${_cachedArticlesKey}_detail_$articleId');
    if (cached == null || cached.isEmpty) return null;

    final decoded = jsonDecode(cached);
    if (decoded is! Map) {
      throw const FormatException('Cached article data has an invalid format.');
    }
    return ArticleDetail.fromJson(
      Map<String, dynamic>.from(decoded),
      isOffline: true,
    );
  }

  static Future<ArticleDetail?> getCachedFirebaseArticleDetail(
    String firebaseDocumentId,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final cached = prefs.getString(
      '${_cachedArticlesKey}_firebase_detail_$firebaseDocumentId',
    );
    if (cached == null || cached.isEmpty) return null;

    final decoded = jsonDecode(cached);
    if (decoded is! Map) {
      throw const FormatException('Cached article data has an invalid format.');
    }
    return ArticleDetail.fromJson(
      Map<String, dynamic>.from(decoded),
      isOffline: true,
    );
  }

  static Future<ArticleDetail> fetchArticleById({
    required String articleId,
    String? baseUrl,
    http.Client? client,
  }) async {
    if (AppConfig.firebaseNewsEnabled && baseUrl == null) {
      if (!RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(articleId) ||
          int.tryParse(articleId) == 0) {
        throw const FormatException('Article ID is invalid.');
      }
      try {
        final firebaseArticle = await FirebaseContentRepository()
            .fetchArticleById(articleId)
            .timeout(_requestTimeout);
        if (firebaseArticle == null) {
          throw const HttpException('Article not found.');
        }
        final id = int.tryParse(firebaseArticle.id) ?? 0;
        final article = ArticleDetail(
          id: id,
          title: firebaseArticle.title,
          slug: firebaseArticle.slug,
          summary: firebaseArticle.summary,
          content: firebaseArticle.content,
          categoryName: firebaseArticle.categoryName,
          viewsCount: firebaseArticle.viewsCount,
          readTimeMinutes: firebaseArticle.readTimeMinutes,
          imageUrl: firebaseArticle.imageUrl,
          publishedAt: firebaseArticle.publishedAt,
          firebaseDocumentId: firebaseArticle.id,
          publisherName: firebaseArticle.publisherName,
          authorName: firebaseArticle.authorName,
        );
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          '${_cachedArticlesKey}_firebase_detail_$articleId',
          jsonEncode(article.toJson()),
        );
        if (id > 0) {
          await prefs.setString(
            '${_cachedArticlesKey}_detail_$id',
            jsonEncode(article.toJson()),
          );
        }
        return article;
      } catch (_) {
        final cached = await getCachedFirebaseArticleDetail(articleId);
        if (cached != null) {
          return cached;
        }
        final numericId = int.tryParse(articleId);
        if (numericId != null && numericId > 0) {
          final cachedByNumericId = await getCachedArticleDetail(numericId);
          if (cachedByNumericId != null) return cachedByNumericId;
        }
        rethrow;
      }
    }

    if (!RegExp(r'^[0-9]+$').hasMatch(articleId)) {
      throw const FormatException('Article ID must be a positive integer.');
    }
    final id = int.tryParse(articleId);
    if (id == null || id <= 0) {
      throw const FormatException('Article ID must be a positive integer.');
    }

    final uri = AppConfig.apiUri('api/articles/$id/', baseUrl: baseUrl);
    Future<ArticleDetail?> cachedArticle() => getCachedArticleDetail(id);

    late final http.Response response;
    try {
      response = await (client ?? _httpClient)
          .get(uri, headers: const {'Accept': 'application/json'})
          .timeout(_requestTimeout);
    } on SocketException {
      final cached = await cachedArticle();
      if (cached != null) return cached;
      rethrow;
    } on TimeoutException {
      final cached = await cachedArticle();
      if (cached != null) return cached;
      rethrow;
    } on http.ClientException {
      final cached = await cachedArticle();
      if (cached != null) return cached;
      rethrow;
    }

    if (response.statusCode != 200) {
      if (response.statusCode == 404) {
        throw HttpException('Article not found.', uri: uri);
      }
      throw HttpException(
        ApiResponse.failureMessage(
          response,
          fallback: 'Failed to load article (HTTP ${response.statusCode}).',
        ),
        uri: uri,
      );
    }

    final decoded = ApiResponse.decodeJson(response, service: 'Article');
    if (decoded is! Map) {
      throw const FormatException('Article response has an invalid format.');
    }
    final article = ArticleDetail.fromJson(
      Map<String, dynamic>.from(decoded),
      baseUri: uri,
    );
    if (article.id != id) {
      throw const FormatException(
        'Article response ID does not match the requested article.',
      );
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      '${_cachedArticlesKey}_detail_$id',
      jsonEncode(article.toJson()),
    );
    return article;
  }

  static Future<List<ArticleSummary>> fetchPublishedArticles({
    String? baseUrl,
    String? search,
    int? categoryId,
    http.Client? client,
    bool? hasConnection,
  }) async {
    if (AppConfig.firebaseNewsEnabled && baseUrl == null) {
      final page = await fetchPublishedArticlePage(
        search: search,
        categoryId: categoryId,
      );
      return page.items;
    }

    final isConnected = hasConnection ?? await hasInternetConnection();
    final cacheKey = await _cacheKey(search: search, categoryId: categoryId);

    if (!isConnected) {
      final prefs = await SharedPreferences.getInstance();
      final cached = prefs.getString(cacheKey);
      if (cached != null && cached.isNotEmpty) {
        final decoded = jsonDecode(cached);
        final items = decoded is List
            ? decoded
            : decoded is Map && decoded['results'] is List
            ? decoded['results'] as List<dynamic>
            : <dynamic>[];

        return items
            .map(
              (item) => ArticleSummary.fromJson(
                Map<String, dynamic>.from(item as Map),
                baseUri: AppConfig.apiUri('api/articles/', baseUrl: baseUrl),
              ),
            )
            .where((article) => article.status.toLowerCase() == 'published')
            .toList();
      }
      throw const SocketException('No internet connection');
    }

    final queryParameters = <String, String>{};
    if ((search ?? '').trim().isNotEmpty) {
      queryParameters['search'] = search!.trim();
    }
    if (categoryId != null) {
      queryParameters['category'] = categoryId.toString();
    }

    final uri = AppConfig.apiUri(
      'api/articles/',
      baseUrl: baseUrl,
    ).replace(queryParameters: queryParameters);

    final response = await (client ?? _httpClient)
        .get(uri, headers: {'Accept': 'application/json'})
        .timeout(_requestTimeout);

    if (response.statusCode != 200) {
      throw HttpException(
        ApiResponse.failureMessage(
          response,
          fallback: 'Failed to load articles (HTTP ${response.statusCode}).',
        ),
        uri: uri,
      );
    }

    final decoded = ApiResponse.decodeJson(response, service: 'Articles');
    final List<dynamic>? items = decoded is List
        ? decoded
        : decoded is Map && decoded['results'] is List
        ? decoded['results'] as List<dynamic>
        : null;
    if (items == null || items.any((item) => item is! Map)) {
      throw const FormatException('The article service returned invalid data.');
    }

    final articles =
        items
            .map(
              (item) => ArticleSummary.fromJson(
                Map<String, dynamic>.from(item as Map),
                baseUri: AppConfig.apiUri('api/articles/', baseUrl: baseUrl),
              ),
            )
            .where((article) => article.status.toLowerCase() == 'published')
            .toList()
          ..sort((a, b) {
            final aTime =
                a.publishedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
            final bTime =
                b.publishedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
            return bTime.compareTo(aTime);
          });

    await cacheArticlesResponse(
      articles: articles,
      search: search,
      categoryId: categoryId,
    );
    return articles;
  }

  static Future<ArticlePage> fetchPublishedArticlePage({
    String? search,
    int? categoryId,
    FirebaseArticlePage? cursor,
    int limit = 20,
  }) async {
    if (!AppConfig.firebaseNewsEnabled) {
      final items = await fetchPublishedArticles(
        search: search,
        categoryId: categoryId,
      );
      return ArticlePage(items: items, hasMore: false);
    }

    return _fetchFirebaseArticlePage(
      search: search,
      categoryId: categoryId,
      cursor: cursor,
      limit: limit,
    ).timeout(_requestTimeout);
  }

  static Future<ArticlePage> _fetchFirebaseArticlePage({
    String? search,
    int? categoryId,
    FirebaseArticlePage? cursor,
    int limit = 20,
  }) async {
    final repository = FirebaseContentRepository();
    var page = await repository.fetchPublishedArticlesPage(
      search: search,
      categoryId: categoryId,
      limit: limit,
      startAfter: cursor?.cursor,
    );
    final matchingArticles = [...page.items];
    while (matchingArticles.length < limit && page.hasMore) {
      page = await repository.fetchPublishedArticlesPage(
        search: search,
        categoryId: categoryId,
        limit: limit,
        startAfter: page.cursor,
      );
      matchingArticles.addAll(page.items);
    }

    final normalized = matchingArticles
        .map(
          (item) => ArticleSummary(
            id: int.tryParse(item.id) ?? 0,
            title: item.title,
            slug: item.slug,
            summary: item.summary,
            categoryName: item.categoryName,
            status: item.status,
            viewsCount: item.viewsCount,
            readTimeMinutes: item.readTimeMinutes,
            imageUrl: item.imageUrl,
            publishedAt: item.publishedAt,
            firebaseDocumentId: item.id,
            publisherName: item.publisherName,
            authorName: item.authorName,
          ),
        )
        .where(
          (article) => article.id > 0 || article.firebaseDocumentId != null,
        )
        .toList(growable: false);
    if (cursor == null) {
      await cacheArticlesResponse(
        articles: normalized,
        search: search,
        categoryId: categoryId,
      );
    }
    return ArticlePage(
      items: normalized,
      hasMore: page.hasMore,
      firebasePage: page,
    );
  }
}
