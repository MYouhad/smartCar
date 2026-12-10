import 'package:flutter_test/flutter_test.dart';
import 'package:smartcar/core/presentation/api_error_message.dart';

void main() {
  group('apiErrorMessage', () {
    test('uses the service fallback for server errors', () {
      expect(
        apiErrorMessage(
          {'error': 'Erreur interne'},
          statusCode: 500,
          fallback: 'Something went wrong.',
        ),
        'The service is temporarily unavailable. Please try again.',
      );
    });

    test('uses the supplied fallback when the status is null', () {
      expect(
        apiErrorMessage(
          {'error': 'Erreur interne'},
          fallback: 'Something went wrong.',
        ),
        'Something went wrong.',
      );
    });
  });
}
