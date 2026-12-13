import 'package:flutter_test/flutter_test.dart';
import 'package:et_smartglass/core/services/integration_interfaces.dart';
import 'package:et_smartglass/features/bluetooth/services/obstacle_alert_controller.dart';
import 'package:et_smartglass/features/bluetooth/services/obstacle_alert_port.dart';
import 'package:et_smartglass/models/obstacle_telemetry.dart';

class _RecordingVoiceFeedback implements VoiceFeedbackPort {
  final List<String> spoken = <String>[];
  int stopCount = 0;
  Object? errorToThrow;
  bool throwSynchronously = false;

  @override
  Future<void> speak(String text) {
    if (errorToThrow != null) {
      if (throwSynchronously) {
        throw errorToThrow!;
      }
      return Future<void>.error(errorToThrow!);
    }
    spoken.add(text);
    return Future<void>.value();
  }

  @override
  Future<void> stop() async {
    stopCount += 1;
  }
}

void main() {
  late FakeObstacleTelemetrySource source;
  late _RecordingVoiceFeedback voice;
  late DateTime now;
  late ObstacleAlertController controller;

  setUp(() {
    source = FakeObstacleTelemetrySource();
    voice = _RecordingVoiceFeedback();
    now = DateTime(2026, 12, 14, 10, 0, 0);
    controller = ObstacleAlertController(
      telemetryPort: source,
      voiceFeedback: voice,
      staleAfter: const Duration(seconds: 3),
      alertRepeatCooldown: const Duration(seconds: 4),
      clock: () => now,
    );
  });

  tearDown(() async {
    controller.dispose();
    await source.dispose();
  });

  test('starts disconnected without claiming path is clear', () {
    expect(controller.state.status, ObstacleAlertStatus.disconnected);
    expect(controller.state.isConnected, isFalse);
    expect(controller.state.latestValidReading, isNull);
    expect(controller.state.isSimulatedSource, isTrue);
    expect(
      controller.state.summaryMessage.toLowerCase(),
      isNot(contains('clear')),
    );
  });

  test(
    'fresh danger reading moves connected state to danger and speaks once',
    () async {
      source.emitConnection(true);
      await Future<void>.delayed(Duration.zero);

      expect(controller.state.status, ObstacleAlertStatus.unknown);
      expect(
        controller.state.unknownReason,
        ObstacleUnknownReason.awaitingReading,
      );
      expect(voice.spoken, isEmpty);

      source.emitReading(
        ObstacleReading(
          distanceMeters: FakeObstacleTelemetrySource.testDangerDistanceMeters,
          level: ObstacleWarningLevel.danger,
          receivedAt: now,
          isSimulated: true,
        ),
      );
      await Future<void>.delayed(Duration.zero);

      expect(controller.state.status, ObstacleAlertStatus.danger);
      expect(controller.state.isConnected, isTrue);
      expect(controller.state.latestValidReading?.distanceMeters, 0.6);
      expect(controller.state.isSimulatedSource, isTrue);
      expect(voice.spoken, <String>[
        'Danger: obstacle 0.6 m ahead. Simulated telemetry.',
      ]);
    },
  );

  test(
    'fresh clear reading transitions to clear only after valid packet',
    () async {
      source.emitConnection(true);
      await Future<void>.delayed(Duration.zero);
      expect(controller.state.status, ObstacleAlertStatus.unknown);

      source.emitReading(
        ObstacleReading(
          distanceMeters: FakeObstacleTelemetrySource.testClearDistanceMeters,
          level: ObstacleWarningLevel.clear,
          receivedAt: now,
          isSimulated: true,
        ),
      );
      await Future<void>.delayed(Duration.zero);

      expect(controller.state.status, ObstacleAlertStatus.clear);
      expect(controller.state.latestValidReading?.distanceMeters, 3.0);
      expect(controller.state.summaryMessage, 'Path clear ahead (3.0 m).');
    },
  );

  test(
    'counterexample 1: connected without readings or after staleAfter stays unknown',
    () async {
      final shortStaleController = ObstacleAlertController(
        telemetryPort: source,
        voiceFeedback: voice,
        staleAfter: const Duration(milliseconds: 60),
        clock: () => now,
      );
      addTearDown(shortStaleController.dispose);

      source.emitConnection(true);
      await Future<void>.delayed(Duration.zero);
      expect(shortStaleController.state.status, ObstacleAlertStatus.unknown);
      expect(
        shortStaleController.state.unknownReason,
        ObstacleUnknownReason.awaitingReading,
      );

      source.emitReading(
        ObstacleReading(
          distanceMeters: FakeObstacleTelemetrySource.testClearDistanceMeters,
          level: ObstacleWarningLevel.clear,
          receivedAt: now,
          isSimulated: true,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(shortStaleController.state.status, ObstacleAlertStatus.clear);

      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(shortStaleController.state.status, ObstacleAlertStatus.unknown);
      expect(
        shortStaleController.state.unknownReason,
        ObstacleUnknownReason.staleReading,
      );
      expect(shortStaleController.state.latestValidReading, isNull);
      expect(
        voice.spoken,
        contains(
          'Sensor reading expired. Path status unknown. Simulated telemetry.',
        ),
      );
    },
  );

  test(
    'rejects reading already older than staleAfter relative to clock',
    () async {
      source.emitConnection(true);
      await Future<void>.delayed(Duration.zero);

      source.emitReading(
        ObstacleReading(
          distanceMeters: FakeObstacleTelemetrySource.testClearDistanceMeters,
          level: ObstacleWarningLevel.clear,
          receivedAt: now.subtract(const Duration(seconds: 4)),
          isSimulated: true,
        ),
      );
      await Future<void>.delayed(Duration.zero);

      expect(controller.state.status, ObstacleAlertStatus.unknown);
      expect(
        controller.state.unknownReason,
        ObstacleUnknownReason.staleReading,
      );
      expect(controller.state.latestValidReading, isNull);
    },
  );

  test(
    'counterexample 2: disconnect and reconnect clears cached reading to unknown',
    () async {
      source.emitConnection(true);
      await Future<void>.delayed(Duration.zero);
      source.emitReading(
        ObstacleReading(
          distanceMeters: FakeObstacleTelemetrySource.testDangerDistanceMeters,
          level: ObstacleWarningLevel.danger,
          receivedAt: now,
          isSimulated: true,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(controller.state.status, ObstacleAlertStatus.danger);
      expect(controller.state.latestValidReading, isNotNull);

      source.emitConnection(false);
      await Future<void>.delayed(Duration.zero);
      expect(controller.state.status, ObstacleAlertStatus.disconnected);
      expect(controller.state.isConnected, isFalse);
      expect(controller.state.latestValidReading, isNull);

      source.emitConnection(true);
      await Future<void>.delayed(Duration.zero);
      expect(controller.state.status, ObstacleAlertStatus.unknown);
      expect(
        controller.state.unknownReason,
        ObstacleUnknownReason.awaitingReading,
      );
      expect(controller.state.latestValidReading, isNull);
    },
  );

  test('ignores obstacle readings emitted while disconnected', () async {
    source.emitReading(
      ObstacleReading(
        distanceMeters: FakeObstacleTelemetrySource.testClearDistanceMeters,
        level: ObstacleWarningLevel.clear,
        receivedAt: now,
        isSimulated: true,
      ),
    );
    await Future<void>.delayed(Duration.zero);

    expect(controller.state.status, ObstacleAlertStatus.disconnected);
    expect(controller.state.latestValidReading, isNull);
    expect(voice.spoken, isEmpty);
  });

  test(
    'counterexample 3: invalid readings transition to unknown and voice errors never crash',
    () async {
      source.emitConnection(true);
      await Future<void>.delayed(Duration.zero);

      final invalidCases = <ObstacleReading>[
        ObstacleReading(
          distanceMeters: double.nan,
          level: ObstacleWarningLevel.clear,
          receivedAt: now,
          isSimulated: true,
        ),
        ObstacleReading(
          distanceMeters: double.infinity,
          level: ObstacleWarningLevel.caution,
          receivedAt: now,
          isSimulated: true,
        ),
        ObstacleReading(
          distanceMeters: -1.0,
          level: ObstacleWarningLevel.danger,
          receivedAt: now,
          isSimulated: true,
        ),
        ObstacleReading(
          distanceMeters: 1.0,
          level: null,
          receivedAt: now,
          isSimulated: true,
        ),
      ];

      for (final invalid in invalidCases) {
        source.emitReading(invalid);
        await Future<void>.delayed(Duration.zero);
        expect(controller.state.status, ObstacleAlertStatus.unknown);
        expect(
          controller.state.unknownReason,
          ObstacleUnknownReason.invalidReading,
        );
        expect(controller.state.latestValidReading, isNull);
      }

      voice.errorToThrow = StateError('TTS engine unavailable');
      voice.throwSynchronously = true;
      source.emitReading(
        ObstacleReading(
          distanceMeters: FakeObstacleTelemetrySource.testDangerDistanceMeters,
          level: ObstacleWarningLevel.danger,
          receivedAt: now,
          isSimulated: true,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(controller.state.status, ObstacleAlertStatus.danger);

      voice.throwSynchronously = false;
      source.emitInvalidReading(receivedAt: now);
      await Future<void>.delayed(Duration.zero);
      expect(controller.state.status, ObstacleAlertStatus.unknown);
      expect(
        controller.state.unknownReason,
        ObstacleUnknownReason.invalidReading,
      );
    },
  );

  test(
    'counterexample 4: repeated danger readings within cooldown do not flood TTS',
    () async {
      source.emitConnection(true);
      await Future<void>.delayed(Duration.zero);

      for (var i = 0; i < 5; i++) {
        now = now.add(const Duration(milliseconds: 200));
        source.emitReading(
          ObstacleReading(
            distanceMeters:
                FakeObstacleTelemetrySource.testDangerDistanceMeters,
            level: ObstacleWarningLevel.danger,
            receivedAt: now,
            isSimulated: true,
          ),
        );
        await Future<void>.delayed(Duration.zero);
      }

      expect(voice.spoken.length, 1);

      now = now.add(const Duration(seconds: 5));
      source.emitReading(
        ObstacleReading(
          distanceMeters: FakeObstacleTelemetrySource.testDangerDistanceMeters,
          level: ObstacleWarningLevel.danger,
          receivedAt: now,
          isSimulated: true,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(voice.spoken.length, 2);

      source.emitReading(
        ObstacleReading(
          distanceMeters: FakeObstacleTelemetrySource.testClearDistanceMeters,
          level: ObstacleWarningLevel.clear,
          receivedAt: now,
          isSimulated: true,
        ),
      );
      await Future<void>.delayed(Duration.zero);

      now = now.add(const Duration(milliseconds: 500));
      source.emitReading(
        ObstacleReading(
          distanceMeters: FakeObstacleTelemetrySource.testDangerDistanceMeters,
          level: ObstacleWarningLevel.danger,
          receivedAt: now,
          isSimulated: true,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(voice.spoken.length, 3);
    },
  );

  test(
    'recovers cleanly across disconnect, reconnect, caution, and clear offline',
    () async {
      source.emitConnection(true);
      await Future<void>.delayed(Duration.zero);
      source.emitReading(
        ObstacleReading(
          distanceMeters: FakeObstacleTelemetrySource.testDangerDistanceMeters,
          level: ObstacleWarningLevel.danger,
          receivedAt: now,
          isSimulated: true,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(controller.state.status, ObstacleAlertStatus.danger);

      source.emitConnection(false);
      await Future<void>.delayed(Duration.zero);
      expect(controller.state.status, ObstacleAlertStatus.disconnected);

      source.emitConnection(true);
      await Future<void>.delayed(Duration.zero);
      expect(controller.state.status, ObstacleAlertStatus.unknown);
      expect(
        controller.state.unknownReason,
        ObstacleUnknownReason.awaitingReading,
      );

      source.emitReading(
        ObstacleReading(
          distanceMeters: FakeObstacleTelemetrySource.testCautionDistanceMeters,
          level: ObstacleWarningLevel.caution,
          receivedAt: now,
          isSimulated: true,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(controller.state.status, ObstacleAlertStatus.caution);
      expect(controller.state.latestValidReading?.distanceMeters, 1.4);

      source.emitReading(
        ObstacleReading(
          distanceMeters: FakeObstacleTelemetrySource.testClearDistanceMeters,
          level: ObstacleWarningLevel.clear,
          receivedAt: now,
          isSimulated: true,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(controller.state.status, ObstacleAlertStatus.clear);
      expect(controller.state.latestValidReading?.distanceMeters, 3.0);
    },
  );

  test('dispose cancels subscriptions and stops notifying listeners', () async {
    var notifications = 0;
    controller.addListener(() => notifications += 1);
    controller.dispose();

    source.emitConnection(true);
    source.emitReading(
      ObstacleReading(
        distanceMeters: FakeObstacleTelemetrySource.testDangerDistanceMeters,
        level: ObstacleWarningLevel.danger,
        receivedAt: now,
        isSimulated: true,
      ),
    );
    await Future<void>.delayed(Duration.zero);

    expect(notifications, 0);
    expect(voice.spoken, isEmpty);
  });
}
