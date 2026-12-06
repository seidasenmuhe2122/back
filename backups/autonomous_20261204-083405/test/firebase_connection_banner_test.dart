import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:royal_pro_flutter/widgets/firebase_connection_banner.dart';

void main() {
  testWidgets('shows a safe Firebase status and invokes retry', (tester) async {
    var retried = false;
    var dismissed = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FirebaseConnectionBanner(
            errorCode: 'unavailable',
            onRetry: () => retried = true,
            onDismiss: () => dismissed = true,
          ),
        ),
      ),
    );

    expect(
      find.textContaining('Firebase could not initialize'),
      findsOneWidget,
    );
    expect(find.textContaining('unavailable'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    expect(retried, isTrue);
    expect(dismissed, isFalse);

    await tester.tap(find.text('Dismiss'));
    expect(dismissed, isTrue);
  });
}
