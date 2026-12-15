/// Response model for GET /api/v1/health.
class HealthResponse {
  final String status;
  final String application;
  final String version;

  const HealthResponse({
    required this.status,
    required this.application,
    required this.version,
  });

  bool get isHealthy => status.toLowerCase() == 'healthy';

  factory HealthResponse.fromJson(Map<String, dynamic> json) {
    final status = json['status'];
    final application = json['application'];
    final version = json['version'];
    if (status is! String || application is! String || version is! String) {
      throw const FormatException('Invalid HealthResponse JSON payload.');
    }
    return HealthResponse(
      status: status,
      application: application,
      version: version,
    );
  }
}
