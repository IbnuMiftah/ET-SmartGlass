import 'package:dio/dio.dart';
import 'package:et_smartglass/core/constants/app_constants.dart';

/// Development/test Dio interceptor returning contract-accurate mock responses
/// so Flutter UI development does not consume live Gemini Free Tier quota.
class MockAiInterceptor extends Interceptor {
  final Duration delay;

  MockAiInterceptor({this.delay = const Duration(milliseconds: 150)});

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (delay > Duration.zero) {
      await Future<void>.delayed(delay);
    }

    if (options.path.endsWith(AppConstants.healthEndpoint)) {
      return handler.resolve(
        Response<Map<String, dynamic>>(
          requestOptions: options,
          statusCode: 200,
          data: {
            'status': 'healthy',
            'application': 'ET-SmartGlass Backend',
            'version': '1.0.0',
          },
        ),
      );
    }

    if (options.path.endsWith(AppConstants.describeEndpoint)) {
      String detailLevel = 'concise';
      final data = options.data;
      if (data is FormData) {
        for (final field in data.fields) {
          if (field.key == 'detail_level') {
            detailLevel = field.value;
          }
        }
      }
      final description = detailLevel == 'detailed'
          ? 'Mock detailed scene: A clear indoor hallway stretches ahead with a wooden door on your right and a table with a bottle on the left.'
          : 'Mock scene: Clear walkway ahead with a door on your right.';

      return handler.resolve(
        Response<Map<String, dynamic>>(
          requestOptions: options,
          statusCode: 200,
          data: {
            'status': 'success',
            'description': description,
            'processing_time_ms': delay.inMilliseconds,
          },
        ),
      );
    }

    if (options.path.endsWith(AppConstants.askEndpoint)) {
      String question = '';
      final data = options.data;
      if (data is FormData) {
        for (final field in data.fields) {
          if (field.key == 'question') {
            question = field.value;
          }
        }
      }
      return handler.resolve(
        Response<Map<String, dynamic>>(
          requestOptions: options,
          statusCode: 200,
          data: {
            'status': 'success',
            'answer': 'Mock answer for "$question": The sign reads Room 204.',
            'processing_time_ms': delay.inMilliseconds,
          },
        ),
      );
    }

    handler.next(options);
  }
}
