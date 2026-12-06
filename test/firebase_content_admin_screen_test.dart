import 'dart:typed_data';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image;
import 'package:royal_pro_flutter/screens/firebase_content_admin_screen.dart';
import 'package:royal_pro_flutter/services/admin_content_service.dart';

class _AdminContentService extends AdminContentService {
  _AdminContentService(this.imageBytes);

  final Uint8List imageBytes;
  String? deletedArticleId;
  Map<String, dynamic>? savedArticle;
  Uint8List? savedCoverImageBytes;
  bool savedRemoveCoverImage = false;
  Object? saveError;
  String? publishedArticleId;

  @override
  Future<List<Map<String, dynamic>>> loadNews() async => [
    if (deletedArticleId != '42')
      {
        'id': '42',
        'title': 'Image preview article',
        'status': 'published',
        'imageContentType': 'image/png',
      },
  ];

  @override
  Future<List<Map<String, dynamic>>> loadTags() async => [];

  @override
  Future<List<Map<String, dynamic>>> loadCategories() async => [
    {'id': '7', 'name': 'World', 'isActive': true},
  ];

  @override
  Future<String> saveNews(
    Map<String, dynamic> data, {
    Uint8List? coverImageBytes,
    bool removeCoverImage = false,
  }) async {
    if (saveError != null) throw saveError!;
    savedArticle = data;
    savedCoverImageBytes = coverImageBytes;
    savedRemoveCoverImage = removeCoverImage;
    return 'new-article-7';
  }

  @override
  Future<void> updateNewsStatus(String articleId, String status) async {
    publishedArticleId = '$articleId:$status';
  }

  @override
  Future<Uint8List?> loadCoverImage(String articleId) async => imageBytes;

  @override
  Future<bool> deleteNews(String articleId) async {
    deletedArticleId = articleId;
    return false;
  }
}

void main() {
  testWidgets('admin image editor decodes and displays stored image bytes', (
    tester,
  ) async {
    final pngBytes = Uint8List.fromList(
      image.encodePng(image.Image(width: 12, height: 12)),
    );
    final service = _AdminContentService(pngBytes);
    await tester.pumpWidget(
      MaterialApp(home: FirebaseContentAdminScreen(service: service)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Manage article image'));
    await tester.pumpAndSettle();

    expect(find.text('Manage article image'), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tapping an article opens its full content editor', (
    tester,
  ) async {
    final service = _AdminContentService(Uint8List(0));
    await tester.pumpWidget(
      MaterialApp(home: FirebaseContentAdminScreen(service: service)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Image preview article'));
    await tester.pumpAndSettle();

    expect(find.text('Edit news'), findsOneWidget);
    expect(find.text('Title'), findsOneWidget);
    expect(find.text('Summary'), findsOneWidget);
    expect(find.text('Content'), findsOneWidget);
    expect(find.text('Publish'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('admin confirms and deletes a post', (tester) async {
    final service = _AdminContentService(Uint8List(0));
    await tester.pumpWidget(
      MaterialApp(home: FirebaseContentAdminScreen(service: service)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Delete article'));
    await tester.pumpAndSettle();
    expect(find.text('Delete news article?'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(service.deletedArticleId, '42');
    expect(find.text('No matching news articles.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('admin can create a news article and publish it', (tester) async {
    final service = _AdminContentService(Uint8List(0));
    await tester.pumpWidget(
      MaterialApp(home: FirebaseContentAdminScreen(service: service)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Create news'));
    await tester.pumpAndSettle();
    expect(find.text('Choose image'), findsOneWidget);
    expect(find.text('Save Draft'), findsOneWidget);
    expect(find.text('Publish'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).at(0), 'New local story');
    await tester.enterText(
      find.byType(TextFormField).at(2),
      'A concise summary.',
    );
    await tester.enterText(
      find.byType(TextFormField).at(3),
      'The full story text.',
    );
    await tester.tap(find.text('Publish'));
    await tester.pumpAndSettle();

    expect(service.savedArticle?['title'], 'New local story');
    expect(service.savedArticle?['status'], 'published');
    expect(service.savedArticle?['categoryId'], 7);
    expect(service.publishedArticleId, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('news save shows the Firebase error code', (tester) async {
    final service = _AdminContentService(Uint8List(0))
      ..saveError = FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
      );
    await tester.pumpWidget(
      MaterialApp(home: FirebaseContentAdminScreen(service: service)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Create news'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), 'New local story');
    await tester.enterText(
      find.byType(TextFormField).at(2),
      'A concise summary.',
    );
    await tester.enterText(
      find.byType(TextFormField).at(3),
      'The full story text.',
    );
    await tester.tap(find.text('Publish'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Unable to save news. Please try again. (Firebase: permission-denied)',
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('news save shows authorization state errors', (tester) async {
    final service = _AdminContentService(Uint8List(0))
      ..saveError = StateError('A verified administrator account is required.');
    await tester.pumpWidget(
      MaterialApp(home: FirebaseContentAdminScreen(service: service)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Create news'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), 'New local story');
    await tester.enterText(
      find.byType(TextFormField).at(2),
      'A concise summary.',
    );
    await tester.enterText(
      find.byType(TextFormField).at(3),
      'The full story text.',
    );
    await tester.tap(find.text('Publish'));
    await tester.pumpAndSettle();

    expect(
      find.text('A verified administrator account is required.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
