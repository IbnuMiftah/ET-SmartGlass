/// Nested error payload inside the FastAPI ErrorResponse envelope.
class ApiErrorDetail {
  final String code;
  final String message;
  final dynamic details;

  const ApiErrorDetail({
    required this.code,
    required this.message,
    this.details,
  });

  factory ApiErrorDetail.fromJson(Map<String, dynamic> json) {
    final code = json['code'];
    final message = json['message'];
    if (code is! String || message is! String) {
      throw const FormatException('Invalid ApiErrorDetail JSON payload.');
    }
    return ApiErrorDetail(
      code: code,
      message: message,
      details: json['details'],
    );
  }
}

/// Standardized backend error envelope matching docs/api/ERROR_HANDLING.md.
class ApiErrorResponse {
  final String status;
  final ApiErrorDetail error;
  final String requestId;

  const ApiErrorResponse({
    required this.status,
    required this.error,
    required this.requestId,
  });

  factory ApiErrorResponse.fromJson(Map<String, dynamic> json) {
    final status = json['status'];
    final error = json['error'];
    final requestId = json['request_id'];
    if (status is! String ||
        error is! Map<String, dynamic> ||
        requestId is! String) {
      throw const FormatException('Invalid ApiErrorResponse JSON payload.');
    }
    return ApiErrorResponse(
      status: status,
      error: ApiErrorDetail.fromJson(error),
      requestId: requestId,
    );
  }
}
