
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:royal_pro_flutter/services/public_announcements_service.dart';

void main() {
  test('parses published Firebase announcement documents', () {
    final announcement = PublicAnnouncement.fromMap('notice-42', {
      'title': 'Published update',
      'body': 'A real announcement.',
      'articleId': '123',
      'imageUrl': 'https://cdn.example.test/notice.jpg',
      'publishedAt': '2026-11-06T05:00:00.000Z',
    });

    expect(announcement.id, 'notice-42');
    expect(announcement.title, 'Published update');
    expect(announcement.body, 'A real announcement.');
    expect(announcement.articleId, 123);
    expect(announcement.imageUrl, 'https://cdn.example.test/notice.jpg');
    expect(announcement.publishedAt, DateTime.utc(2026, 11, 6, 5));
  });

  test('rejects incomplete Firebase announcement records', () {
    expect(
      () => PublicAnnouncement.fromMap('notice-42', {
        'title': '',
        'body': 'Invalid record.',
        'publishedAt': '2026-11-06T05:00:00.000Z',
      }),
      throwsFormatException,
    );
  });

  test(
    'reports and skips malformed documents without hiding valid notices',
    () {
      final reportedErrors = <FlutterErrorDetails>[];
      final originalErrorHandler = FlutterError.onError;
      FlutterError.onError = reportedErrors.add;
      try {
        final announcements = PublicAnnouncementsService.parseAnnouncements([
          (
            id: 'notice-valid',
            data: {
              'title': 'Valid notice',
              'body': 'Visible to readers.',
              'publishedAt': '2026-11-06T05:00:00.000Z',
            },
          ),
          (
            id: 'notice-invalid',
            data: {
              'title': '',
              'body': 'Malformed notice.',
              'publishedAt': '2026-11-06T05:00:00.000Z',
            },
          ),
        ]);

        expect(announcements, hasLength(1));
        expect(announcements.single.id, 'notice-valid');
        expect(reportedErrors, hasLength(1));
      } finally {
        FlutterError.onError = originalErrorHandler;
      }
    },
  );

  test('admin announcement CRUD uses Firestore emulator integration', () {},
      skip: 'Run with Firebase Auth and Firestore emulators.');

  test('rejects announcements without a valid Firebase image URL', () {
    expect(
      () => PublicAnnouncement.fromMap('notice-42', {
        'title': 'Published update',
        'body': 'A real announcement.',
        'imageUrl': 'javascript:alert(1)',
        'publishedAt': '2026-11-06T05:00:00.000Z',
      }),
      throwsFormatException,
    );
  });

  test('announcement authorization is enforced by Firestore Security Rules', () {},
      skip: 'Run with Firebase Auth and Firestore emulators.');

}
