import 'dart:async';

import 'package:et_smartglass/features/camera/services/android_camera_access.dart';
import 'package:et_smartglass/features/camera/services/camera_link_monitor.dart';
import 'package:et_smartglass/features/voice/services/speech_engine.dart';
import 'package:et_smartglass/features/voice/services/voice_feedback_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'uses only an explicit local IPv4 selection and user-specified path',
    () {
      expect(
        discoveredCameraUrl(
          service: (address: '192.168.1.5', port: 8443),
          path: '/still',
          secure: true,
        ).toString(),
        'https://192.168.1.5:8443/still',
      );
      for (final endpoint in [
        (address: '8.8.8.8', port: 80),
        (address: '192.168.1.5', port: 0),
      ]) {
        expect(
          () => discoveredCameraUrl(
            service: endpoint,
            path: '/still',
            secure: true,
          ),
          throwsFormatException,
        );
      }
      for (final path in ['//other.host/still', '/image?token=x', 'image']) {
        expect(
          () => discoveredCameraUrl(
            service: (address: '192.168.1.5', port: 8443),
            path: path,
            secure: true,
          ),
          throwsFormatException,
        );
      }
    },
  );

  test(
    'Wi-Fi alone never confirms recovery or speaks a camera response',
    () async {
      final events = StreamController<CameraWifiState>.broadcast(sync: true);
      final engine = FakeSpeechEngine();
      final voice = VoiceFeedbackService(engine: engine);
      final monitor = CameraLinkMonitor(events.stream, voice: voice);
      addTearDown(() async {
        monitor.dispose();
        voice.dispose();
        await events.close();
      });

      events.add((available: true, revision: 1));
      expect(monitor.status, CameraLink.available);
      expect(engine.attemptedTexts, isEmpty);
      monitor.beginCapture()(true);
      expect(monitor.status, CameraLink.confirmed);
      final late = monitor.beginCapture();
      events.add((available: false, revision: 2));
      expect(monitor.status, CameraLink.lost);
      expect(engine.attemptedTexts, ['Glasses camera unavailable.']);
      late(true); // A completed still from before the Wi-Fi loss.
      expect(monitor.status, CameraLink.lost);
      events.add((available: true, revision: 3));
      expect(monitor.status, CameraLink.available);
      expect(voice.pendingCount, 0);
      monitor.beginCapture()(true);
      expect(monitor.status, CameraLink.confirmed);
      expect(
        voice.pendingUtterances.single.text,
        'Glasses camera responding again.',
      );
      final switched = monitor.beginCapture();
      events.add((available: true, revision: 4));
      expect(monitor.status, CameraLink.available);
      switched(true);
      expect(monitor.status, CameraLink.available);
      monitor.endpointChanged();
      expect(monitor.status, CameraLink.available);
      expect(voice.pendingCount, 0);
    },
  );

  test(
    'the first no-Wi-Fi event invalidates a confirmed still and late results after dispose',
    () async {
      final events = StreamController<CameraWifiState>.broadcast(sync: true);
      final monitor = CameraLinkMonitor(events.stream);
      monitor.beginCapture()(true);
      expect(monitor.status, CameraLink.confirmed);
      events.add((available: false, revision: 0));
      expect(monitor.status, CameraLink.lost);
      final late = monitor.beginCapture();
      monitor.dispose();
      late(true);
      expect(monitor.status, CameraLink.lost);
      await events.close();
    },
  );
}
