import 'package:flutter_test/flutter_test.dart';
import 'package:et_smartglass/core/services/api_service.dart';

/// Tests for ApiResult wrapper — no network calls needed.
void main() {
  group('ApiResult', () {
    test('success result has data and no error', () {
      const result = ApiResult.success('A busy street.');
      expect(result.isSuccess, true);
      expect(result.data, 'A busy street.');
      expect(result.error, isNull);
    });

    test('failure result has error and no data', () {
      const result = ApiResult<String>.failure('Connection timed out.');
      expect(result.isSuccess, false);
      expect(result.error, 'Connection timed out.');
      expect(result.data, isNull);
    });

    test('success with null data is not success', () {
      const result = ApiResult<String>.success(null);
      expect(result.isSuccess, false);
    });

    test('failure with empty string error is failure', () {
      const result = ApiResult<String>.failure('');
      expect(result.isSuccess, false);
    });

    test('success works with bool type', () {
      const result = ApiResult.success(true);
      expect(result.isSuccess, true);
      expect(result.data, true);
    });
  });
}
