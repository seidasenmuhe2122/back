import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import '../services/firebase_content_repository.dart';

class ArticleImage extends StatelessWidget {
  static const _cacheEntryLimit = 16;
  static const _imageCacheMaxEntries = 250;
  static const _imageCacheStalePeriod = Duration(days: 30);
  static const _imageLoadTimeout = Duration(seconds: 20);
  static const _fadeInDuration = Duration(milliseconds: 220);

  static final CacheManager _imageCacheManager = CacheManager(
    Config(
      'venapp-article-images',
      stalePeriod: _imageCacheStalePeriod,
      maxNrOfCacheObjects: _imageCacheMaxEntries,
    ),
  );
  static final LinkedHashMap<String, Future<File?>> _firestoreImageCache =
      LinkedHashMap<String, Future<File?>>();

  const ArticleImage({
    super.key,
    required this.imageUrl,
    this.cacheWidth = 640,
    this.fit = BoxFit.cover,
  });

  final String? imageUrl;
  final int? cacheWidth;
  final BoxFit fit;

  static Future<File?> _imageFile(String cacheKey, String articleId) {
    final cached = _firestoreImageCache.remove(cacheKey);
    if (cached != null) {
      _firestoreImageCache[cacheKey] = cached;
      return cached;
    }

    final future = _loadFirestoreImageFile(cacheKey, articleId);
    _firestoreImageCache[cacheKey] = future;
    unawaited(
      future.then<void>(
        (file) {
          if (file == null) _removeCachedFuture(cacheKey, future);
        },
        onError: (Object _, StackTrace __) {
          _removeCachedFuture(cacheKey, future);
        },
      ),
    );
    while (_firestoreImageCache.length > _cacheEntryLimit) {
      _firestoreImageCache.remove(_firestoreImageCache.keys.first);
    }
    return future;
  }

  static void _removeCachedFuture(String cacheKey, Future<File?> future) {
    if (identical(_firestoreImageCache[cacheKey], future)) {
      _firestoreImageCache.remove(cacheKey);
    }
  }

  static Future<File?> _loadFirestoreImageFile(
    String cacheKey,
    String articleId,
  ) async {
    final cached = await _imageCacheManager.getFileFromCache(cacheKey);
    if (cached != null && await cached.file.exists()) {
      final bytes = await cached.file.readAsBytes();
      if (_hasImageSignature(bytes)) return cached.file;
      await _imageCacheManager.removeFile(cacheKey);
    }

    final snapshot = await FirebaseFirestore.instance
        .collection('news')
        .doc(articleId)
        .collection('images')
        .doc('cover')
        .get()
        .timeout(_imageLoadTimeout);
    final data = snapshot.data();
    if (data == null) return null;
    final bytes = FirebaseContentRepository.imageBytesFromFirestore(
      data['data'],
    );
    final contentType = data['contentType'];
    if (bytes == null ||
        contentType is! String ||
        !FirebaseContentRepository.isValidImageData(bytes, contentType)) {
      return null;
    }

    return _imageCacheManager.putFile(
      cacheKey,
      bytes,
      fileExtension: switch (contentType) {
        'image/jpeg' => 'jpg',
        'image/png' => 'png',
        'image/webp' => 'webp',
        _ => throw FormatException('Unsupported image type: $contentType'),
      },
    );
  }

  static bool _hasImageSignature(Uint8List bytes) =>
      FirebaseContentRepository.isValidImageData(bytes, 'image/jpeg') ||
      FirebaseContentRepository.isValidImageData(bytes, 'image/png') ||
      FirebaseContentRepository.isValidImageData(bytes, 'image/webp');

  static Uri? safeImageUri(String? value) =>
      FirebaseContentRepository.safeExternalImageUri(value);

  Widget _imageFileWidget(File file) {
    return Image.file(
      file,
      fit: fit,
      cacheWidth: cacheWidth,
      frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
        if (wasSynchronouslyLoaded) return child;
        return AnimatedOpacity(
          opacity: frame == null ? 0 : 1,
          duration: _fadeInDuration,
          curve: Curves.easeOut,
          child: child,
        );
      },
      errorBuilder: (_, __, ___) => const _ArticleImagePlaceholder(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final value = imageUrl?.trim();
    if (value == null || value.isEmpty) return const _ArticleImagePlaceholder();
    final uri = Uri.tryParse(value);
    if (uri?.scheme == 'firestore' && uri?.host == 'news') {
      final parts = uri!.pathSegments;
      if (parts.length != 3 ||
          parts[1] != 'images' ||
          parts[2] != 'cover' ||
          !RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(parts[0])) {
        return const _ArticleImagePlaceholder();
      }
      final future = _imageFile(value, parts[0]);
      return FutureBuilder<File?>(
        future: future,
        builder: (context, snapshot) {
          final file = snapshot.data;
          if (file != null) return _imageFileWidget(file);
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const _ArticleImagePlaceholder();
          }
          return const _ArticleImagePlaceholder();
        },
      );
    }
    final networkUri = safeImageUri(value);
    if (networkUri == null) return const _ArticleImagePlaceholder();
    return CachedNetworkImage(
      imageUrl: networkUri.toString(),
      cacheKey: networkUri.toString(),
      cacheManager: _imageCacheManager,
      fadeInDuration: _fadeInDuration,
      fadeInCurve: Curves.easeOut,
      placeholder: (_, __) => const _ArticleImagePlaceholder(),
      errorWidget: (_, __, ___) => const _ArticleImagePlaceholder(),
      imageBuilder: (context, imageProvider) => Image(
        image: ResizeImage(imageProvider, width: cacheWidth),
        fit: fit,
      ),
    );
  }
}

class _ArticleImagePlaceholder extends StatelessWidget {
  const _ArticleImagePlaceholder();

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return ColoredBox(
      color: const Color(0xFF101A2C),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.newspaper_rounded, size: 34, color: colorScheme.primary),
            const SizedBox(height: 6),
            Text(
              'VEN APP',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: Colors.white70,
                letterSpacing: 1.4,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
