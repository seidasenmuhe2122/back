import 'dart:convert';

import 'package:http/http.dart' as http;

class ApiResponse {
  static dynamic decodeJson(http.Response response, {required String service}) {
    if (response.statusCode == 204 && response.body.isEmpty) return null;
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw FormatException(
        failureMessage(response, fallback: '$service request failed.'),
      );
    }

    final contentType = response.headers['content-type']
        ?.split(';')
        .first
        .trim()
        .toLowerCase();
    if (contentType == 'text/html' ||
        contentType == 'application/xhtml+xml' ||
        response.body.trim().isEmpty) {
      throw FormatException('$service returned invalid data.');
    }
    try {
      return jsonDecode(response.body);
    } on FormatException {
      throw FormatException('$service returned invalid data.');
    }
  }

  static String failureMessage(
    http.Response response, {
    required String fallback,
  }) {
    switch (response.statusCode) {
      case 400:
        return backendMessage(response) ??
            'Check the submitted information and try again.';
      case 401:
        return 'Your session has expired. Sign in again.';
      case 403:
        return 'You are not authorized to perform this action.';
      case 404:
        return 'The requested service could not be found.';
      case 405:
        return 'The service does not allow this request method.';
      case 429:
        return 'Too many requests. Please try again later.';
    }
    if (response.statusCode >= 500) {
      return 'The service is temporarily unavailable. Please try again later.';
    }
    return backendMessage(response) ?? fallback;
  }

  static String? backendMessage(http.Response response) {
    final contentType = response.headers['content-type']
        ?.split(';')
        .first
        .trim()
        .toLowerCase();
    if (contentType == 'text/html' ||
        contentType == 'application/xhtml+xml' ||
        response.body.trim().isEmpty) {
      return null;
    }

    dynamic decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      return null;
    }
    if (decoded is! Map) return null;

    for (final key in ['detail', 'error', 'message']) {
      final message = _safeMessage(decoded[key]);
      if (message != null) return message;
    }
    for (final entry in decoded.entries) {
      final message = _safeMessage(entry.value);
      if (message != null) {
        return '${entry.key.toString().replaceAll('_', ' ')}: $message';
      }
    }
    return null;
  }

  static String? _safeMessage(Object? value) {
    final message = value is List
        ? value.whereType<String>().join(' ')
        : value is String
        ? value
        : null;
    if (message == null) return null;
    final normalized = message.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (normalized.isEmpty ||
        normalized.contains('<') ||
        RegExp(
          r'\b(traceback|stack trace|authorization|access token|refresh token|password|secret|private key)\b',
          caseSensitive: false,
        ).hasMatch(normalized)) {
      return null;
    }
    return normalized.length <= 240
        ? normalized
        : '${normalized.substring(0, 237)}...';
  }
}
