import 'dart:collection';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

class ArticleImage extends StatelessWidget {
  static final LinkedHashMap<String, Future<Uint8List?>> _firestoreImageCache = LinkedHashMap();
  const ArticleImage({
    super.key,
    required this.imageUrl,
    this.cacheWidth = 640,
    this.fit = BoxFit.cover,
  });

  final String? imageUrl;
  final int? cacheWidth;
  final BoxFit fit;

  static Future<Uint8List?> _imageBytes(String cacheKey, String articleId) {
    final cached = _firestoreImageCache.remove(cacheKey);
    if (cached != null) {
      _firestoreImageCache[cacheKey] = cached;
      return cached;
    }
    final future = () async {
      final snapshot = await FirebaseFirestore.instance
          .collection('news')
          .doc(articleId)
          .collection('images')
          .doc('cover')
          .get();
      final raw = snapshot.data()?['data'];
      return raw is Uint8List && raw.isNotEmpty ? raw : null;
    }();
    _firestoreImageCache[cacheKey] = future;
    while (_firestoreImageCache.length > 16) {
      _firestoreImageCache.remove(_firestoreImageCache.keys.first);
    }
    return future;
  }

  static Uri? safeImageUri(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasAuthority || uri.host.isEmpty || uri.userInfo.isNotEmpty || !{'http', 'https'}.contains(uri.scheme.toLowerCase()) || _isLocalOrPrivateHost(uri.host.toLowerCase())) return null;
    return uri;
  }

  static bool _isLocalOrPrivateHost(String host) {
    if (host == 'localhost' || host.endsWith('.localhost') || host.endsWith('.local') || host.contains(':')) return true;
    final octets = host.split('.');
    if (octets.length != 4 || octets.any((octet) => !RegExp(r'^\d{1,3}$').hasMatch(octet))) return false;
    final address = octets.map(int.parse).toList(growable: false);
    if (address.any((octet) => octet > 255)) return true;
    final first = address[0], second = address[1];
    return first == 0 || first == 10 || first == 127 || (first == 169 && second == 254) || (first == 172 && second >= 16 && second <= 31) || (first == 192 && second == 168) || (first == 100 && second >= 64 && second <= 127);
  }

  @override
  Widget build(BuildContext context) {
    final value = imageUrl?.trim();
    if (value == null || value.isEmpty) return const _ArticleImagePlaceholder();
    final uri = Uri.tryParse(value);
    if (uri?.scheme == 'firestore' && uri?.host == 'news') {
      final parts = uri!.pathSegments;
      if (parts.length != 3 || parts[1] != 'images' || parts[2] != 'cover' || !RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(parts[0])) return const _ArticleImagePlaceholder();
      final future = _imageBytes(value, parts[0]);
      return FutureBuilder<Uint8List?>(
        future: future,
        builder: (context, snapshot) {
          final bytes = snapshot.data;
          if (bytes != null) return Image.memory(bytes, fit: fit, cacheWidth: cacheWidth, errorBuilder: (_, __, ___) => const _ArticleImagePlaceholder());
          if (snapshot.connectionState == ConnectionState.waiting) return const _ArticleImagePlaceholder(showProgress: true);
          return const _ArticleImagePlaceholder();
        },
      );
    }
    final networkUri = safeImageUri(value);
    if (networkUri == null) return const _ArticleImagePlaceholder();
    return Image.network(networkUri.toString(), fit: fit, cacheWidth: cacheWidth,
      frameBuilder: (context, child, frame, wasSynchronouslyLoaded) => wasSynchronouslyLoaded || frame != null ? child : const _ArticleImagePlaceholder(showProgress: true),
      errorBuilder: (context, error, stackTrace) => const _ArticleImagePlaceholder());
  }
}

class _ArticleImagePlaceholder extends StatelessWidget {
  const _ArticleImagePlaceholder({this.showProgress = false});
  final bool showProgress;
  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return ColoredBox(color: const Color(0xFF101A2C), child: Center(child: showProgress
      ? SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2, color: colorScheme.primary))
      : Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.newspaper_rounded, size: 34, color: colorScheme.primary),
          const SizedBox(height: 6),
          Text('VEN APP', style: Theme.of(context).textTheme.labelSmall?.copyWith(color: Colors.white70, letterSpacing: 1.4, fontWeight: FontWeight.w700)),
        ])));
  }
}
