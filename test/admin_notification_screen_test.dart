import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:royal_pro_flutter/screens/admin_notification_screen.dart';
import 'package:royal_pro_flutter/services/admin_notification_service.dart';

class _FakeNotificationService extends AdminNotificationService {
  final Completer<Map<String, dynamic>> sendResult =
      Completer<Map<String, dynamic>>();
  int historyRequests = 0;
  int sendRequests = 0;

  @override
  Future<List<Map<String, dynamic>>> history() async {
    historyRequests++;
    return const [];
  }

  @override
  Future<Map<String, dynamic>> send({
    required String title,
    required String body,
    String? idempotencyKey,
  }) {
    sendRequests++;
    return sendResult.future;
  }
}

class _InvalidHistoryService extends AdminNotificationService {
  @override
  Future<List<Map<String, dynamic>>> history() async {
    throw const FormatException('unexpected HTML response');
  }
}

void main() {
  testWidgets('prevents duplicate sends and refreshes history after success', (
    tester,
  ) async {
    final service = _FakeNotificationService();
    await tester.pumpWidget(
      MaterialApp(home: AdminNotificationScreen(service: service)),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'Mock title');
    await tester.enterText(find.byType(TextField).at(1), 'Mock body');

    await tester.tap(find.widgetWithText(FilledButton, 'Send notification'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Send'));
    await tester.pump();

    expect(service.sendRequests, 1);
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Send notification'),
          )
          .onPressed,
      isNull,
    );

    service.sendResult.complete({
      'id': 1,
      'is_sent': true,
      'delivery_status': 'sent',
    });
    await tester.pumpAndSettle();

    expect(service.historyRequests, 2);
    expect(find.text('Notification accepted by Firebase Cloud Messaging.'), findsOneWidget);
  });

  testWidgets('shows a readable error instead of a raw decode exception', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: AdminNotificationScreen(service: _InvalidHistoryService())),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('The notification server returned invalid data.'),
      findsOneWidget,
    );
    expect(find.textContaining('FormatException'), findsNothing);
  });
}
