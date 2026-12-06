import 'package:flutter_test/flutter_test.dart';
import 'package:royal_pro_flutter/services/share_service.dart';

void main() {
  group('ShareService.buildArticleUri', () {
    test('uses the app-owned scheme when no public site is configured', () {
      expect(
        ShareService.buildArticleUri(articleId: '42', baseUrl: null).toString(),
        'venapp://article/42',
      );
      expect(
        ShareService.buildArticleUri(articleId: '42', baseUrl: '').toString(),
        'venapp://article/42',
      );
    });

    test('keeps configured HTTPS article links', () {
      expect(
        ShareService.buildArticleUri(
          articleId: '42',
          baseUrl: 'https://news.example///',
        ).toString(),
        'https://news.example/article/42',
      );
    });
  });
}
