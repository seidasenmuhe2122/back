import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:royal_pro_flutter/screens/firebase_public_announcement_screen.dart';

void main() {
  testWidgets('requires valid content before allowing publish', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: FirebasePublicAnnouncementScreen()),
    );

    await tester.tap(find.text('Publish to everyone'));
    await tester.pumpAndSettle();

    expect(find.text('Enter a title.'), findsOneWidget);
    expect(find.text('Enter a message.'), findsOneWidget);
  });

  testWidgets('validates an optional article ID', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: FirebasePublicAnnouncementScreen()),
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Title'),
      'Announcement',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Message'),
      'Public message',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Article ID (optional)'),
      '0',
    );

    await tester.tap(find.text('Publish to everyone'));
    await tester.pumpAndSettle();

    expect(find.text('Enter a positive article ID.'), findsOneWidget);
  });
}
