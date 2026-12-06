import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:royal_pro_flutter/services/api_response.dart';

void main() {
  test('decodes JSON success and accepts an empty 204 response', () {
    expect(
      ApiResponse.decodeJson(
        http.Response(
          '{"result":true}',
          200,
          headers: {'content-type': 'application/json'},
        ),
        service: 'API',
      ),
      {'result': true},
    );
    expect(
      ApiResponse.decodeJson(http.Response('', 204), service: 'API'),
      isNull,
    );
  });

  test('maps common HTTP failures to safe user-facing messages', () {
    final cases = {
      400: 'title: Enter a title.',
      401: 'Your session has expired. Sign in again.',
      403: 'You are not authorized to perform this action.',
      404: 'The requested service could not be found.',
      405: 'The service does not allow this request method.',
      429: 'Too many requests. Please try again later.',
      500: 'The service is temporarily unavailable. Please try again later.',
    };

    for (final entry in cases.entries) {
      final response = http.Response(
        '{"title":["Enter a title."]}',
        entry.key,
        headers: {'content-type': 'application/json'},
      );
      expect(
        ApiResponse.failureMessage(response, fallback: 'Request failed.'),
        entry.value,
        reason: 'HTTP ${entry.key}',
      );
    }
  });

  test('never surfaces HTML or internal server details', () {
    final html = http.Response(
      '<html><body>internal proxy details</body></html>',
      404,
      headers: {'content-type': 'text/html'},
    );
    expect(
      ApiResponse.failureMessage(html, fallback: 'Request failed.'),
      'The requested service could not be found.',
    );
    expect(
      () => ApiResponse.decodeJson(html, service: 'API'),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          'message',
          'The requested service could not be found.',
        ),
      ),
    );

    final htmlSuccess = http.Response(
      '<html><body>unexpected login page</body></html>',
      200,
      headers: {'content-type': 'text/html'},
    );
    expect(
      () => ApiResponse.decodeJson(htmlSuccess, service: 'API'),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          'message',
          'API returned invalid data.',
        ),
      ),
    );

    final serverError = http.Response(
      '{"detail":"Traceback: secret=do-not-show"}',
      500,
      headers: {'content-type': 'application/json'},
    );
    expect(
      ApiResponse.failureMessage(serverError, fallback: 'Request failed.'),
      'The service is temporarily unavailable. Please try again later.',
    );

    final malformed = http.Response(
      '{invalid',
      200,
      headers: {'content-type': 'application/json'},
    );
    expect(
      () => ApiResponse.decodeJson(malformed, service: 'API'),
      throwsA(isA<FormatException>()),
    );
  });
}
