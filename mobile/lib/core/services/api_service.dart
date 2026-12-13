import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:et_smartglass/core/constants/app_constants.dart';

/// Result wrapper returned by every API call.
class ApiResult<T> {
  final T? data;
  final String? error;
  bool get isSuccess => error == null && data != null;

  const ApiResult.success(this.data) : error = null;
  const ApiResult.failure(this.error) : data = null;
}

/// HTTP client for the FastAPI backend.
class ApiService {
  ApiService._();
  static final ApiService instance = ApiService._();

  late final Dio _dio = Dio(
    BaseOptions(
      baseUrl: AppConstants.backendBaseUrl,
      connectTimeout: const Duration(milliseconds: AppConstants.connectTimeoutMs),
      receiveTimeout: const Duration(milliseconds: AppConstants.receiveTimeoutMs),
      headers: {'Accept': 'application/json'},
    ),
  )..interceptors.add(_LoggingInterceptor());

  // ── Health ────────────────────────────────────────────────────────────────

  Future<ApiResult<bool>> checkHealth() async {
    try {
      final response = await _dio.get(AppConstants.healthEndpoint);
      return ApiResult.success(response.statusCode == 200);
    } on DioException catch (e) {
      return ApiResult.failure(_mapError(e));
    }
  }

  // ── Describe ──────────────────────────────────────────────────────────────

  Future<ApiResult<String>> describe(File imageFile) async {
    try {
      final formData = FormData.fromMap({
        'image': await MultipartFile.fromFile(
          imageFile.path,
          filename: 'image.jpg',
        ),
      });
      final response = await _dio.post(AppConstants.describeEndpoint, data: formData);
      final String description = response.data['description'] as String;
      return ApiResult.success(description);
    } on DioException catch (e) {
      return ApiResult.failure(_mapError(e));
    } catch (e) {
      return ApiResult.failure('Unexpected error: $e');
    }
  }

  // ── Ask ───────────────────────────────────────────────────────────────────

  Future<ApiResult<String>> ask(File imageFile, String question) async {
    try {
      final formData = FormData.fromMap({
        'image': await MultipartFile.fromFile(
          imageFile.path,
          filename: 'image.jpg',
        ),
        'question': question,
      });
      final response = await _dio.post(AppConstants.askEndpoint, data: formData);
      final String answer = response.data['answer'] as String;
      return ApiResult.success(answer);
    } on DioException catch (e) {
      return ApiResult.failure(_mapError(e));
    } catch (e) {
      return ApiResult.failure('Unexpected error: $e');
    }
  }

  // ── Error mapping ─────────────────────────────────────────────────────────

  String _mapError(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return 'Connection timed out. Please check your internet and try again.';
      case DioExceptionType.connectionError:
        return 'Cannot reach the server. Make sure you are connected to the network.';
      case DioExceptionType.badResponse:
        final status = e.response?.statusCode;
        if (status == 413) return 'Image is too large. Please use a smaller image.';
        if (status == 415) return 'Unsupported image format.';
        if (status == 429) return 'Too many requests. Please wait a moment and try again.';
        if (status != null && status >= 500) return 'Server error. Please try again later.';
        return 'Request failed (status $status).';
      default:
        return 'Something went wrong. Please try again.';
    }
  }
}

class _LoggingInterceptor extends Interceptor {
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    debugPrint('[API] ${options.method} ${options.uri}');
    super.onRequest(options, handler);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    debugPrint('[API] Error: ${err.message}');
    super.onError(err, handler);
  }
}
