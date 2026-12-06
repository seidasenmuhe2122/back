import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:royal_pro_flutter/widgets/article_image.dart';

void main() {
  test('accepts only credential-free HTTP image URLs', () {
    expect(
      ArticleImage.safeImageUri('https://cdn.example.test/photo.jpg')?.host,
      'cdn.example.test',
    );
    expect(
      ArticleImage.safeImageUri('firestore://news/42/images/cover?v=1'),
      isNull,
    );
    expect(ArticleImage.safeImageUri('javascript:alert(1)'), isNull);
    expect(ArticleImage.safeImageUri('file:///private/photo.jpg'), isNull);
    expect(
      ArticleImage.safeImageUri('https://user:pass@example.test/a'),
      isNull,
    );
    expect(ArticleImage.safeImageUri('//example.test/photo.jpg'), isNull);
    expect(ArticleImage.safeImageUri('http://127.0.0.1/image.jpg'), isNull);
    expect(ArticleImage.safeImageUri('https://10.0.0.2/image.jpg'), isNull);
  });

  testWidgets('shows the branded fallback for a missing image URL', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: SizedBox(
          width: 240,
          height: 135,
          child: ArticleImage(imageUrl: null),
        ),
      ),
    );

    expect(find.text('VEN APP'), findsOneWidget);
    expect(find.byIcon(Icons.newspaper_rounded), findsOneWidget);
  });

  testWidgets('uses a disk-cached provider and a fade for network images', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: SizedBox(
          width: 240,
          height: 135,
          child: ArticleImage(imageUrl: 'https://cdn.example.test/photo.jpg'),
        ),
      ),
    );

    final image = tester.widget<CachedNetworkImage>(
      find.byType(CachedNetworkImage),
    );
    expect(image.cacheManager, isNotNull);
    expect(image.fadeInDuration, const Duration(milliseconds: 220));
    expect(image.fadeInCurve, Curves.easeOut);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('VEN APP'), findsOneWidget);
  });

  testWidgets('shows the branded fallback for an unsupported image URL', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: SizedBox(
          width: 240,
          height: 135,
          child: ArticleImage(imageUrl: 'file:///private/missing.jpg'),
        ),
      ),
    );

    expect(find.text('VEN APP'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
