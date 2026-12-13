import 'dart:io';

/// Abstract contract for capturing an image snapshot.
/// Smartphone camera implements this now; Abdurahman's ESP32-CAM HTTP service
/// will plug into this interface in Phase 4.
abstract interface class CameraImageSource {
  Future<File?> captureSnapshot();
}

/// Integration interface for Abdurahman's future Text-to-Speech service.
abstract interface class VoiceFeedbackPort {
  Future<void> speak(String text);
  Future<void> stop();
}

/// Integration interface for Abdurahman's future Speech-to-Text service.
abstract interface class VoiceInputPort {
  Future<String?> listenForQuestion();
}

/// Integration interface for Abdurahman's future BLE hardware telemetry service.
abstract interface class HardwareStatusPort {
  Stream<bool> get connectionStatusStream;
}
