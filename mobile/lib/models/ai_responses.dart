/// Supported detail levels for POST /api/v1/ai/describe.
enum DescribeDetailLevel {
  concise('concise', 'Concise'),
  detailed('detailed', 'Detailed');

  const DescribeDetailLevel(this.apiValue, this.label);
  final String apiValue;
  final String label;
}

/// Response model for POST /api/v1/ai/describe.
class DescribeResponse {
  final String status;
  final String description;
  final int processingTimeMs;

  const DescribeResponse({
    required this.status,
    required this.description,
    required this.processingTimeMs,
  });

  factory DescribeResponse.fromJson(Map<String, dynamic> json) {
    final status = json['status'];
    final description = json['description'];
    final processingTimeMs = json['processing_time_ms'];
    if (status is! String ||
        description is! String ||
        processingTimeMs is! int) {
      throw const FormatException('Invalid DescribeResponse JSON payload.');
    }
    return DescribeResponse(
      status: status,
      description: description,
      processingTimeMs: processingTimeMs,
    );
  }
}

/// Response model for POST /api/v1/ai/ask.
class AskResponse {
  final String status;
  final String answer;
  final int processingTimeMs;

  const AskResponse({
    required this.status,
    required this.answer,
    required this.processingTimeMs,
  });

  factory AskResponse.fromJson(Map<String, dynamic> json) {
    final status = json['status'];
    final answer = json['answer'];
    final processingTimeMs = json['processing_time_ms'];
    if (status is! String || answer is! String || processingTimeMs is! int) {
      throw const FormatException('Invalid AskResponse JSON payload.');
    }
    return AskResponse(
      status: status,
      answer: answer,
      processingTimeMs: processingTimeMs,
    );
  }
}

/// Local on-device OCR result model (no backend /read endpoint implemented).
class ReadResponse {
  final String status;
  final String extractedText;
  final bool hasText;
  final int processingTimeMs;

  const ReadResponse({
    required this.status,
    required this.extractedText,
    required this.hasText,
    required this.processingTimeMs,
  });
}
