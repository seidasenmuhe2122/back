import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:royal_pro_flutter/services/firebase_content_repository.dart';

void main() {
  group('FirebaseContentRepository', () {
    test('normalizes Firestore article data into the app model', () {
      final publishedAt = DateTime.utc(2026, 10, 1, 12);
      final article = FirebaseContentRepository.normalizeArticleSummary({
        'id': '42',
        'title': 'Dawn update',
        'slug': 'dawn-update',
        'summary': '<p>Short summary</p>',
        'status': 'published',
        'category_name': 'Technology',
        'viewsCount': 12,
        'readTimeMinutes': 3,
        'image_url': 'https://example.com/image.webp',
        'publisher': 'VEN News',
        'author_name': 'Reporter',
        'publishedAt': Timestamp.fromDate(publishedAt),
      });

      expect(article.id, '42');
      expect(article.title, 'Dawn update');
      expect(article.categoryName, 'Technology');
      expect(article.imageUrl, 'https://example.com/image.webp');
      expect(article.publisherName, 'VEN News');
      expect(article.authorName, 'Reporter');
      expect(article.summary, 'Short summary');
      expect(article.publishedAt?.isAtSameMomentAs(publishedAt), isTrue);
    });

    test('normalizes article detail timestamps and legacy image fields', () {
      final publishedAt = DateTime.utc(2026, 10, 2);
      final article = FirebaseContentRepository.normalizeArticleDetail({
        'id': 42,
        'title': 'Dawn update',
        'category_name': 'Technology',
        'content': '<p>Full story</p>',
        'image_url': 'https://example.com/cover.jpg',
        'published_at': Timestamp.fromDate(publishedAt),
      });

      expect(article.id, '42');
      expect(article.categoryName, 'Technology');
      expect(article.content, 'Full story');
      expect(article.imageUrl, 'https://example.com/cover.jpg');
      expect(article.publishedAt?.isAtSameMomentAs(publishedAt), isTrue);
    });

    test('uses the update time for published legacy posts', () {
      final updatedAt = DateTime.utc(2026, 10, 3);
      final article = FirebaseContentRepository.normalizeArticleSummary({
        'id': 'legacy_news_document',
        'articleId': 57,
        'title': 'Published legacy post',
        'status': 'published',
        'updatedAt': Timestamp.fromDate(updatedAt),
      });

      expect(article.id, 'legacy_news_document');
      expect(article.publishedAt?.isAtSameMomentAs(updatedAt), isTrue);
    });

    test('falls back to legacy image and source field names when primary ones are blank', () {
      final article = FirebaseContentRepository.normalizeArticleSummary({
        'id': '43',
        'title': 'Legacy image fields',
        'imageUrl': '',
        'image_url': 'https://example.com/legacy.jpg',
        'publisher': '',
        'source': 'VEN Desk',
      });

      expect(article.imageUrl, 'https://example.com/legacy.jpg');
      expect(article.publisherName, 'VEN Desk');
    });

    test('uses the direct Firestore image reference for binary images', () {
      final updatedAt = DateTime.utc(2026, 11, 17, 6, 45);
      final article = FirebaseContentRepository.normalizeArticleSummary({
        'id': 'draft-article_42',
        'title': 'Firestore image',
        'imageContentType': 'image/png',
        'imageUpdatedAt': Timestamp.fromDate(updatedAt),
        'imageUrl': 'https://legacy.example.test/old.jpg',
      });

      final imageUri = Uri.parse(article.imageUrl!);
      expect(imageUri.scheme, 'firestore');
      expect(imageUri.host, 'news');
      expect(imageUri.path, '/draft-article_42/images/cover');
      expect(
        imageUri.queryParameters['v'],
        '${updatedAt.microsecondsSinceEpoch}',
      );
    });

    test('uses a Firestore binary image reference in article details', () {
      final article = FirebaseContentRepository.normalizeArticleDetail({
        'id': '42',
        'title': 'Article details',
        'imageContentType': 'image/jpeg',
        'imageUrl': 'https://legacy.example.test/old.jpg',
      });

      expect(Uri.parse(article.imageUrl!).path, '/42/images/cover');
    });

    test('retains the stored Firestore cover URL', () {
      final article = FirebaseContentRepository.normalizeArticleSummary({
        'id': 'stored-cover',
        'title': 'Stored cover',
        'imageUrl': FirebaseContentRepository.firestoreCoverImageUrl(
          'stored-cover',
        ),
      });

      expect(article.imageUrl, 'firestore://news/stored-cover/images/cover');
    });

    test('matches all normalized search terms against article text', () {
      final article = FirebaseContentRepository.normalizeArticleSummary({
        'title': 'Climate policy update',
        'summary': 'Regional forecast',
      });

      expect(
        FirebaseContentRepository.matchesSearch(article, 'climate forecast'),
        isTrue,
      );
      expect(
        FirebaseContentRepository.matchesSearch(article, 'climate ocean'),
        isFalse,
      );
      expect(FirebaseContentRepository.matchesSearch(article, '  '), isTrue);
    });

    test('preserves Amharic search terms', () {
      final article = FirebaseContentRepository.normalizeArticleSummary({
        'title': 'የአማርኛ ዜና ዛሬ',
        'summary': 'የአየር ሁኔታ ዝርዝር',
      });

      expect(
        FirebaseContentRepository.matchesSearch(article, 'አማርኛ ዜና'),
        isTrue,
      );
      expect(
        FirebaseContentRepository.matchesSearch(article, 'አማርኛ ስፖርት'),
        isFalse,
      );
    });

    test('validates image signatures, content types, and maximum size', () {
      final jpeg = Uint8List.fromList([0xff, 0xd8, 0xff, 0x00]);
      final png = Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10]);
      final webp = Uint8List.fromList([
        0x52,
        0x49,
        0x46,
        0x46,
        0x04,
        0x00,
        0x00,
        0x00,
        0x57,
        0x45,
        0x42,
        0x50,
      ]);

      expect(
        FirebaseContentRepository.isValidImageData(jpeg, 'image/jpeg'),
        isTrue,
      );
      expect(
        FirebaseContentRepository.isValidImageData(png, 'image/png'),
        isTrue,
      );
      expect(
        FirebaseContentRepository.isValidImageData(webp, 'image/webp'),
        isTrue,
      );
      expect(
        FirebaseContentRepository.isValidImageData(jpeg, 'image/png'),
        isFalse,
      );
      expect(
        FirebaseContentRepository.isValidImageData(jpeg, 'image/svg+xml'),
        isFalse,
      );
      expect(
        FirebaseContentRepository.isValidImageData(
          Uint8List(FirebaseContentRepository.maxImageBytes + 1),
          'image/webp',
        ),
        isFalse,
      );
    });

    test('reads Firestore Blob image data and legacy byte arrays', () {
      final bytes = Uint8List.fromList([0xff, 0xd8, 0xff]);

      expect(
        FirebaseContentRepository.imageBytesFromFirestore(Blob(bytes)),
        bytes,
      );
      expect(FirebaseContentRepository.imageBytesFromFirestore(bytes), bytes);
      expect(
        FirebaseContentRepository.imageBytesFromFirestore('invalid'),
        isNull,
      );
    });

    test('normalizes category metadata from Firestore documents', () {
      final category = FirebaseContentRepository.normalizeCategory({
        'id': 'tech',
        'name': 'Technology',
        'slug': 'technology',
        'order': 4,
      });

      expect(category.id, 'tech');
      expect(category.name, 'Technology');
      expect(category.slug, 'technology');
      expect(category.order, 4);
    });
  });
}
