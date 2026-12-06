import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:royal_pro_flutter/widgets/notification_badge_button.dart';

void main() {
  testWidgets('shows unread count on the notifications bell', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          appBar: AppBar(
            actions: const [NotificationBadgeButton(unreadCount: 4)],
          ),
        ),
      ),
    );

    expect(find.text('4'), findsOneWidget);
    expect(find.byTooltip('Notifications (4 unread)'), findsOneWidget);
  });

  testWidgets('hides the badge when there are no unread notices', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          appBar: AppBar(
            actions: const [NotificationBadgeButton(unreadCount: 0)],
          ),
        ),
      ),
    );

    expect(find.byType(Badge), findsOneWidget);
    expect(find.text('0'), findsNothing);
    expect(find.byTooltip('Notifications'), findsOneWidget);
  });
}
