import 'package:flutter/material.dart';

class NotificationBadgeButton extends StatelessWidget {
  const NotificationBadgeButton({
    super.key,
    required this.unreadCount,
    this.onPressed,
  });

  final int unreadCount;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final label = unreadCount > 99 ? '99+' : '$unreadCount';
    return IconButton(
      tooltip: unreadCount > 0
          ? 'Notifications ($unreadCount unread)'
          : 'Notifications',
      onPressed: onPressed,
      icon: Badge(
        isLabelVisible: unreadCount > 0,
        label: Text(label),
        child: const Icon(Icons.notifications_none_rounded),
      ),
    );
  }
}
