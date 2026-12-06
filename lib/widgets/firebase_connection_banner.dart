import 'package:flutter/material.dart';

class FirebaseConnectionBanner extends MaterialBanner {
  FirebaseConnectionBanner({
    super.key,
    required this.errorCode,
    required this.onRetry,
    required this.onDismiss,
  }) : super(
         content: Text(
           'Firebase could not initialize ($errorCode). Online articles and '
           'other connected features may be unavailable; cached content may still work.',
         ),
         actions: [
           TextButton(onPressed: onRetry, child: const Text('Retry')),
           TextButton(onPressed: onDismiss, child: const Text('Dismiss')),
         ],
       );

  final String errorCode;
  final VoidCallback onRetry;
  final VoidCallback onDismiss;
}
