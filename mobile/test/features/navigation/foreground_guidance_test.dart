import 'dart:async';

import 'package:et_smartglass/features/navigation/services/walking_navigation_controller.dart';
import 'package:et_smartglass/features/navigation/services/walking_navigation_ports.dart';
import 'package:et_smartglass/features/voice/models/voice_utterance.dart';
import 'package:et_smartglass/features/voice/services/speech_engine.dart';
import 'package:et_smartglass/features/voice/services/voice_feedback_service.dart';
import 'package:flutter_test/flutter_test.dart';

class _Device implements WalkingLocationSource, PedestrianRouteSource {
  final updates = StreamController<LocationFix>.broadcast(sync: true);
  final origin = GeoPoint(9.01, 38.74);
  final finish = GeoPoint(9.013, 38.74);
  DateTime now = DateTime.utc(2026);
  Completer<LocationFix>? pendingPermission;
  int requests = 0;

  LocationFix get fix => LocationFix(origin, 5, now);

  @override
  Future<LocationFix> current() async => pendingPermission?.future ?? fix;

  @override
  Stream<LocationFix> watch() => updates.stream;

  @override
  Future<List<WalkingStep>> route(GeoPoint origin, GeoPoint destination) async {
    requests++;
    return [
      WalkingStep('Walk north.', [origin, destination]),
    ];
  }
}

void main() {
  testWidgets(
    'queued turns age out during safety speech despite subsequent good fixes',
    (tester) async {
      final device = _Device();
      final engine = FakeSpeechEngine();
      final voice = VoiceFeedbackService(engine: engine);
      final guidance = WalkingNavigationController(
        location: device,
        routes: device,
        voice: voice,
        clock: () => device.now,
      );
      try {
        await voice.enqueue('Live alert', priority: VoicePriority.safety);
        await guidance.start(device.finish);
        expect(voice.pendingUtterances.single.text, 'Walk north.');
        device.now = device.now.add(const Duration(seconds: 6));
        await tester.pump(const Duration(seconds: 6));
        device.updates.add(device.fix);
        device.now = device.now.add(const Duration(seconds: 6));
        await tester.pump(const Duration(seconds: 6));
        expect(guidance.status, WalkingStatus.guiding);
        expect(voice.pendingCount, 0);
        expect(engine.activeText, 'Live alert');
        expect(engine.stopCount, 0);
      } finally {
        guidance.dispose();
        voice.dispose();
        await device.updates.close();
      }
    },
  );

  test(
    'background cancels guidance without resuming stale speech on return',
    () async {
      final device = _Device();
      final engine = FakeSpeechEngine();
      final voice = VoiceFeedbackService(engine: engine);
      final guidance = WalkingNavigationController(
        location: device,
        routes: device,
        voice: voice,
        clock: () => device.now,
      );
      addTearDown(() async {
        guidance.dispose();
        voice.dispose();
        await device.updates.close();
      });

      await voice.enqueue('Live alert', priority: VoicePriority.safety);
      await guidance.start(device.finish);
      expect(voice.pendingCount, 1);
      guidance.setForeground(false);
      expect(guidance.status, WalkingStatus.paused);
      expect(voice.pendingCount, 0);
      guidance.setForeground(true);
      device.now = device.now.add(const Duration(seconds: 1));
      device.updates.add(device.fix);
      expect(guidance.instruction, isNull);
      expect(engine.activeText, 'Live alert');
      expect(engine.stopCount, 0);
    },
  );

  test(
    'pending GPS permission can resolve after return but does not send in background',
    () async {
      final device = _Device();
      final guidance = WalkingNavigationController(
        location: device,
        routes: device,
        clock: () => device.now,
      );
      addTearDown(() async {
        guidance.dispose();
        await device.updates.close();
      });

      device.pendingPermission = Completer<LocationFix>();
      final first = guidance.start(device.finish);
      guidance.setForeground(false);
      device.pendingPermission!.complete(device.fix);
      await first;
      expect(device.requests, 0);
      expect(guidance.status, WalkingStatus.paused);

      guidance.setForeground(true);
      device.pendingPermission = Completer<LocationFix>();
      final retry = guidance.start(device.finish);
      guidance.setForeground(false);
      guidance.setForeground(true);
      device.pendingPermission!.complete(device.fix);
      await retry;
      expect(device.requests, 1);
      expect(guidance.status, WalkingStatus.guiding);
    },
  );
}
