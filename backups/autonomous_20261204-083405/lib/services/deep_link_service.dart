import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';

class DeepLinkService {
  DeepLinkService({this.initialLinkLoader, this.linkStreamLoader});

  final AppLinks _appLinks = AppLinks();
  final Future<Uri?> Function()? initialLinkLoader;
  final Stream<Uri> Function()? linkStreamLoader;
  final StreamController<String> _linkStreamController =
      StreamController.broadcast();
  Future<void>? _initialization;
  StreamSubscription<Uri>? _uriSubscription;
  String? _pendingInitialArticleId;

  Stream<String> get linkStream => _linkStreamController.stream;

  String? consumeInitialArticleId() {
    final articleId = _pendingInitialArticleId;
    _pendingInitialArticleId = null;
    return articleId;
  }

  static String buildArticleUrl({required String articleId, String? baseUrl}) {
    final normalizedBase = baseUrl?.trim().replaceAll(RegExp(r'/+$'), '') ?? '';
    if (normalizedBase.isEmpty) {
      return 'venapp://article/$articleId';
    }
    return '$normalizedBase/article/$articleId';
  }

  static bool isValidArticleId(String? articleId) {
    if (articleId == null ||
        !RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(articleId)) {
      return false;
    }
    if (articleId.toLowerCase() == 'latest') return false;
    final parsedId = int.tryParse(articleId);
    return parsedId == null || parsedId > 0;
  }

  static String? extractArticleIdFromUri(Uri? uri) {
    if (uri == null) return null;

    final segments = uri.pathSegments
        .where((segment) => segment.trim().isNotEmpty)
        .toList();
    if (segments.length == 2 && segments[0].toLowerCase() == 'article') {
      final articleId = segments[1];
      return isValidArticleId(articleId) ? articleId : null;
    }

    if (segments.length == 2 && segments[0].toLowerCase() == 'articles') {
      final articleId = segments[1];
      return isValidArticleId(articleId) ? articleId : null;
    }

    if (segments.length == 1 &&
        int.tryParse(segments[0]) != null &&
        isValidArticleId(segments[0])) {
      return segments[0];
    }

    return null;
  }

  Future<void> initialize() => _initialization ??= _initialize();

  Future<void> _initialize() async {
    try {
      final initialLink =
          await (initialLinkLoader?.call() ?? _appLinks.getInitialLink());
      if (initialLink != null && initialLink.toString().isNotEmpty) {
        _pendingInitialArticleId = extractArticleIdFromUri(initialLink);
        _linkStreamController.add(initialLink.toString());
      }
    } catch (e) {
      if (kDebugMode) {
        print('Initial deep link failed: $e');
      }
    }

    final linkStream = linkStreamLoader?.call() ?? _appLinks.uriLinkStream;
    _uriSubscription = linkStream.listen(
      (Uri uri) {
        _linkStreamController.add(uri.toString());
      },
      onError: (error) {
        if (kDebugMode) {
          print('Deep link stream error: $error');
        }
      },
    );
  }

  void dispose() {
    _uriSubscription?.cancel();
    _linkStreamController.close();
  }
}
