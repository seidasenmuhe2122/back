import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:royal_pro_flutter/services/deep_link_service.dart';

void main() {
  test('retains the initial deep link across asynchronous startup', () async {
    final initialLink = Completer<Uri?>();
    final incomingLinks = StreamController<Uri>();
    var initialLinkReads = 0;
    final service = DeepLinkService(
      initialLinkLoader: () {
        initialLinkReads++;
        return initialLink.future;
      },
      linkStreamLoader: () => incomingLinks.stream,
    );
    final receivedLink = service.linkStream.first;
    final initialization = service.initialize();

    initialLink.complete(Uri.parse('https://news.example/article/42'));

    expect(await receivedLink, 'https://news.example/article/42');
    await initialization;
    expect(service.consumeInitialArticleId(), '42');
    expect(service.consumeInitialArticleId(), isNull);
    await service.initialize();
    expect(initialLinkReads, 1);

    final incomingLink = service.linkStream.first;
    incomingLinks.add(Uri.parse('https://news.example/article/43'));
    expect(await incomingLink, 'https://news.example/article/43');

    service.dispose();
    await incomingLinks.close();
  });

  test('continues listening when reading the initial link fails', () async {
    final incomingLinks = StreamController<Uri>();
    final service = DeepLinkService(
      initialLinkLoader: () async => throw StateError('link unavailable'),
      linkStreamLoader: () => incomingLinks.stream,
    );
    final initialization = service.initialize();
    await initialization;
    final incomingLink = service.linkStream.first;

    incomingLinks.add(Uri.parse('https://news.example/article/44'));

    expect(await incomingLink, 'https://news.example/article/44');
    service.dispose();
    await incomingLinks.close();
  });

  test('accepts valid positive article IDs from supported paths', () {
    for (final uri in [
      Uri.parse('https://news.example/article/42'),
      Uri.parse('https://news.example/articles/7/'),
      Uri.parse('https://news.example/123'),
      Uri.parse('venapp://article/8'),
    ]) {
      expect(DeepLinkService.extractArticleIdFromUri(uri), isNotNull);
    }
    expect(DeepLinkService.isValidArticleId('42'), isTrue);
    expect(DeepLinkService.isValidArticleId('legacy_news-42'), isTrue);
  });

  test('rejects non-positive, empty, and malformed article IDs', () {
    for (final id in ['', '0', '-1', '+2', 'bad/id']) {
      expect(DeepLinkService.isValidArticleId(id), isFalse);
    }
    for (final uri in [
      Uri.parse('https://news.example/article/0'),
      Uri.parse('https://news.example/articles/-2'),
      Uri.parse('https://news.example/article/bad%2Fid'),
      Uri.parse('https://news.example/article/'),
    ]) {
      expect(DeepLinkService.extractArticleIdFromUri(uri), isNull);
    }
  });

  test('builds an app-owned article link without a website domain', () {
    expect(
      DeepLinkService.buildArticleUrl(articleId: '42'),
      'venapp://article/42',
    );
  });
}
