import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:royal_pro_flutter/config/app_config.dart';
import 'package:royal_pro_flutter/services/article_service.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('ArticleService.classifyRequestFailure', () {
    test('reports offline only when no network connection is available', () {
      expect(
        ArticleService.classifyRequestFailure(
          error: Exception('request failed'),
          hasConnection: false,
        ),
        ArticleRequestFailure.noConnection,
      );
    });

    group('ArticleRequestSequence', () {
      test(
        'keeps a slow older response from replacing newer results',
        () async {
          final sequence = ArticleRequestSequence();
          final olderResponse = Completer<List<int>>();
          final newerResponse = Completer<List<int>>();
          var visibleResults = <int>[];

          Future<void> runRequest(Future<List<int>> response) async {
            final requestId = sequence.begin();
            final results = await response;
            if (sequence.isCurrent(requestId)) visibleResults = results;
          }

          final olderRequest = runRequest(olderResponse.future);
          final newerRequest = runRequest(newerResponse.future);
          newerResponse.complete([2]);
          await newerRequest;
          olderResponse.complete([1]);
          await olderRequest;

          expect(visibleResults, [2]);
        },
      );

      test(
        'rapid consecutive requests only leave the latest request current',
        () {
          final sequence = ArticleRequestSequence();
          final first = sequence.begin();
          final second = sequence.begin();
          final third = sequence.begin();

          expect(sequence.isCurrent(first), isFalse);
          expect(sequence.isCurrent(second), isFalse);
          expect(sequence.isCurrent(third), isTrue);
        },
      );

      test('disposal invalidates an in-flight request', () {
        final sequence = ArticleRequestSequence();
        final requestId = sequence.begin();

        sequence.dispose();

        expect(sequence.isCurrent(requestId), isFalse);
      });
    });

    group('ArticleService.fetchPublishedArticles', () {
      test(
        'reads the canonical Firestore feed when no API base URL is passed',
        () async {
          late Uri requestedUri;
          final client = MockClient((request) async {
            requestedUri = request.url;
            return http.Response(
              jsonEncode([
                {
                  'id': 7,
                  'title': 'Published story',
                  'slug': 'published-story',
                  'category_name': 'News',
                  'status': 'published',
                  'published_at': '2026-11-25T10:00:00Z',
                },
              ]),
              200,
              headers: {'content-type': 'application/json'},
            );
          });

          final articles = await ArticleService.fetchPublishedArticles(
            client: client,
            hasConnection: true,
          );

          expect(requestedUri.origin, AppConfig.adminApiBaseUrl);
          expect(requestedUri.path, '/api/articles/');
          expect(articles.single.id, 7);
          expect(articles.single.status, 'published');
          client.close();
        },
        skip: 'Requires the Firestore Emulator; public release builds do not call the Render API.',
      );

      test('filters drafts from public article responses', () async {
        final client = MockClient(
          (_) async => http.Response(
            jsonEncode([
              {'id': 7, 'title': 'Published story', 'status': 'published'},
              {'id': 8, 'title': 'Private draft', 'status': 'draft'},
            ]),
            200,
            headers: {'content-type': 'application/json'},
          ),
        );

        final articles = await ArticleService.fetchPublishedArticles(
          baseUrl: 'https://api.example.test',
          client: client,
          hasConnection: true,
        );

        expect(articles.map((article) => article.title), ['Published story']);
        client.close();
      });

      test(
        'preserves filters, sorting, and a paginated results envelope',
        () async {
          late Uri requestedUri;
          final client = MockClient((request) async {
            requestedUri = request.url;
            return http.Response(
              jsonEncode({
                'count': 2,
                'next': 'https://api.example.test/api/articles/?page=2',
                'previous': null,
                'results': [
                  {
                    'id': 1,
                    'title': 'Older',
                    'status': 'published',
                    'published_at': '2026-01-01T00:00:00Z',
                  },
                  {
                    'id': 2,
                    'title': 'Newer',
                    'status': 'published',
                    'published_at': '2026-02-01T00:00:00Z',
                  },
                ],
              }),
              200,
            );
          });

          final articles = await ArticleService.fetchPublishedArticles(
            baseUrl: 'https://api.example.test',
            search: 'climate',
            categoryId: 7,
            client: client,
            hasConnection: true,
          );

          expect(requestedUri.queryParameters, {
            'search': 'climate',
            'category': '7',
          });
          expect(articles.map((article) => article.id), [2, 1]);
          client.close();
        },
      );

      test(
        'surfaces HTTP failures without treating them as empty results',
        () async {
          final client = MockClient((_) async => http.Response('{}', 503));

          await expectLater(
            ArticleService.fetchPublishedArticles(
              baseUrl: 'https://api.example.test',
              client: client,
              hasConnection: true,
            ),
            throwsA(isA<HttpException>()),
          );

          client.close();
        },
      );
    });

    test(
      'classifies socket, timeout, and client errors as service failures',
      () {
        for (final error in [
          const SocketException('Failed host lookup'),
          TimeoutException('request timed out'),
          http.ClientException('request failed'),
        ]) {
          expect(
            ArticleService.classifyRequestFailure(
              error: error,
              hasConnection: true,
            ),
            ArticleRequestFailure.serviceUnavailable,
          );
        }
      },
    );

    test('does not classify HTTP/application errors as offline', () {
      expect(
        ArticleService.classifyRequestFailure(
          error: const HttpException('HTTP 404'),
          hasConnection: true,
        ),
        ArticleRequestFailure.requestFailed,
      );
    });
  });

  group('ArticleDetail.fromJson', () {
    test('parses the backend detail payload and formats rich text', () {
      final article = ArticleDetail.fromJson({
        'id': 12,
        'title': 'A test article',
        'slug': 'a-test-article',
        'summary': '<p>A &amp; B</p>',
        'content': '<p>First paragraph.</p><p>Second<br>line.</p>',
        'category_name': 'Technology',
        'views_count': 7,
        'read_time_minutes': 3,
        'published_at': '2026-10-01T12:00:00Z',
      });

      expect(article.id, 12);
      expect(article.slug, 'a-test-article');
      expect(article.summary, 'A & B');
      expect(article.paragraphs, ['First paragraph.', 'Second', 'line.']);
      expect(article.categoryName, 'Technology');
      expect(article.viewsCount, 7);
      expect(article.publishedAt, DateTime.utc(2026, 10, 1, 12));
    });

    test('preserves Amharic text and optional source attribution', () {
      final article = ArticleDetail.fromJson({
        'id': 14,
        'title': 'የዛሬ ዜና',
        'content': '<p>የአማርኛ ይዘት</p>',
        'source': 'News Desk',
        'author_name': 'Reporter',
      });

      expect(article.title, 'የዛሬ ዜና');
      expect(article.content, 'የአማርኛ ይዘት');
      expect(article.publisherName, 'News Desk');
      expect(article.authorName, 'Reporter');
    });

    test('uses the available cover image when image_url is empty', () {
      final article = ArticleSummary.fromJson({
        'id': 15,
        'title': 'Image fallback',
        'image_url': '',
        'cover_image': '/media/articles/cover.jpg',
      }, baseUri: Uri.parse('https://api.example.test/api/articles/'));

      expect(
        article.imageUrl,
        'https://api.example.test/media/articles/cover.jpg',
      );
    });

    test('rejects unsafe and path-traversing image references', () {
      for (final imageUrl in [
        'javascript:alert(1)',
        'file:///private/image.jpg',
        '//other.example.test/image.jpg',
        '/../private/image.jpg',
      ]) {
        expect(
          ArticleSummary.fromJson(
            {'id': 16, 'image_url': imageUrl},
            baseUri: Uri.parse('https://api.example.test/api/articles/'),
          ).imageUrl,
          isNull,
        );
      }
    });

    test('falls back to summary when backend content is empty', () {
      final article = ArticleDetail.fromJson({
        'id': 2,
        'title': 'Summary only',
        'summary': '<p>Readable summary</p>',
        'content': '',
      });

      expect(article.content, 'Readable summary');
      expect(article.paragraphs, ['Readable summary']);
    });
  });

  group('ArticleService.fetchArticleById', () {
    test(
      'requests the existing numeric detail endpoint and caches the article',
      () async {
        late Uri requestedUri;
        final client = MockClient((request) async {
          requestedUri = request.url;
          expect(request.headers['accept'], 'application/json');
          return http.Response(
            jsonEncode({
              'id': 12,
              'title': 'API article',
              'slug': 'api-article',
              'summary': 'Short summary',
              'content': '<p>Full text</p>',
              'category_name': 'News',
            }),
            200,
          );
        });

        final article = await ArticleService.fetchArticleById(
          articleId: '12',
          baseUrl: 'https://api.example.test/',
          client: client,
        );

        expect(
          requestedUri.toString(),
          'https://api.example.test/api/articles/12/',
        );
        expect(article.title, 'API article');
        expect(article.content, 'Full text');
        expect(article.isOffline, isFalse);
        expect(
          (await ArticleService.getCachedArticleDetail(12))?.title,
          'API article',
        );
        client.close();
      },
    );

    test('rejects invalid IDs before making a request', () async {
      var requestCount = 0;
      final client = MockClient((_) async {
        requestCount++;
        return http.Response('{}', 200);
      });

      for (final articleId in ['', '0', '-1', '+2', '12x', 'not-an-id']) {
        await expectLater(
          ArticleService.fetchArticleById(
            articleId: articleId,
            baseUrl: 'https://api.example.test',
            client: client,
          ),
          throwsA(isA<FormatException>()),
        );
      }

      expect(requestCount, 0);
      client.close();
    });

    test(
      'reports not-found responses instead of displaying a fabricated article',
      () async {
        final client = MockClient((_) async => http.Response('{}', 404));

        await expectLater(
          ArticleService.fetchArticleById(
            articleId: '404',
            baseUrl: 'https://api.example.test',
            client: client,
          ),
          throwsA(
            isA<HttpException>().having(
              (error) => error.message,
              'message',
              'Article not found.',
            ),
          ),
        );

        client.close();
      },
    );

    test(
      'uses a previously fetched article when the network is unavailable',
      () async {
        final client = MockClient(
          (_) async => throw const SocketException('offline'),
        );
        final onlineClient = MockClient(
          (_) async => http.Response(
            jsonEncode({
              'id': 8,
              'title': 'Cached article',
              'summary': 'Summary',
              'content': '<p>Cached body</p>',
            }),
            200,
          ),
        );

        await ArticleService.fetchArticleById(
          articleId: '8',
          baseUrl: 'https://api.example.test',
          client: onlineClient,
        );
        final article = await ArticleService.fetchArticleById(
          articleId: '8',
          baseUrl: 'https://api.example.test',
          client: client,
        );

        expect(article.title, 'Cached article');
        expect(article.content, 'Cached body');
        expect(article.isOffline, isTrue);
        onlineClient.close();
        client.close();
      },
    );

    test('rejects malformed JSON shapes and mismatched response IDs', () async {
      final malformedClient = MockClient((_) async => http.Response('[]', 200));
      await expectLater(
        ArticleService.fetchArticleById(
          articleId: '4',
          baseUrl: 'https://api.example.test',
          client: malformedClient,
        ),
        throwsA(isA<FormatException>()),
      );
      malformedClient.close();

      final mismatchClient = MockClient(
        (_) async =>
            http.Response(jsonEncode({'id': 5, 'title': 'Wrong article'}), 200),
      );
      await expectLater(
        ArticleService.fetchArticleById(
          articleId: '4',
          baseUrl: 'https://api.example.test',
          client: mismatchClient,
        ),
        throwsA(isA<FormatException>()),
      );
      mismatchClient.close();
    });
  });
}
