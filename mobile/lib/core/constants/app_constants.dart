/// Application-wide constants for ET-SmartGlass.
class AppConstants {
  AppConstants._();

  // App info
  static const String appName = 'ET-SmartGlass';
  static const String appVersion = '1.0.0';

  // Backend API base URL — update when Samuel deploys the FastAPI server
  static const String backendBaseUrl = 'http://10.0.2.2:8000';
  static const String apiVersion = '/api/v1';

  // Endpoint paths
  static const String describeEndpoint = '$apiVersion/describe';
  static const String askEndpoint = '$apiVersion/ask';
  static const String healthEndpoint = '$apiVersion/health';

  // HTTP timeouts (milliseconds)
  static const int connectTimeoutMs = 10000;
  static const int receiveTimeoutMs = 30000;

  // Image constraints (must match Samuel's backend validation)
  static const int maxImageSizeBytes = 5 * 1024 * 1024; // 5 MB
  static const int targetImageWidth = 1280;
  static const int imageQuality = 85;

  // Camera device (ESP32-CAM) — placeholder until hardware team confirms
  static const String cameraDeviceIp = '<CAMERA_LOCAL_IP>';
  static const String cameraSnapshotPath = '/<CAPTURE_ENDPOINT>';

  // SQLite database
  static const String dbName = 'et_smartglass.db';
  static const int dbVersion = 1;

  // SQLite table names
  static const String tableHistory = 'history';
  static const String tablePreferences = 'preferences';

  // Preference keys
  static const String prefTtsSpeed = 'tts_speed';
  static const String prefTtsPitch = 'tts_pitch';
  static const String prefHighContrast = 'high_contrast';
  static const String prefSaveHistory = 'save_history';
}
