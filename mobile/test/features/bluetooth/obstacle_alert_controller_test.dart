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

  group('timestamp, future, and session-boundary hardening', () {
    testWidgets(
      '1. delayed older clear cannot overwrite newer danger or alter expiry timer',
      (tester) async {
        final testSource = FakeObstacleTelemetrySource();
        final testVoice = _RecordingVoiceFeedback();
        var testNow = DateTime.utc(2026, 12, 16, 17, 0);
        final testController = ObstacleAlertController(
          telemetryPort: testSource,
          voiceFeedback: testVoice,
          staleAfter: const Duration(seconds: 3),
          clock: () => testNow,
        );

        try {
          testSource.emitConnection(true);
          await tester.pump();

          testNow = testNow.add(const Duration(seconds: 2));
          await tester.pump(const Duration(seconds: 2));

          testSource.emitReading(
            ObstacleReading(
              distanceMeters:
                  FakeObstacleTelemetrySource.testDangerDistanceMeters,
              level: ObstacleWarningLevel.danger,
              receivedAt: testNow,
              isSimulated: true,
            ),
          );
          await tester.pump();
          expect(testController.state.status, ObstacleAlertStatus.danger);

          // Deliver delayed clear stamped T+1s (within 3s staleAfter) while still at T+2s.
          testSource.emitReading(
            ObstacleReading(
              distanceMeters:
                  FakeObstacleTelemetrySource.testClearDistanceMeters,
              level: ObstacleWarningLevel.clear,
              receivedAt: testNow.subtract(const Duration(seconds: 1)),
              isSimulated: true,
            ),
          );
          await tester.pump();

          // State must stay danger, and expiry must still happen at T+2s + 3s = T+5s.
          expect(testController.state.status, ObstacleAlertStatus.danger);
          expect(
            testController.state.latestValidReading?.distanceMeters,
            FakeObstacleTelemetrySource.testDangerDistanceMeters,
          );

          testNow = testNow.add(const Duration(milliseconds: 2500));
          await tester.pump(const Duration(milliseconds: 2500));
          expect(testController.state.status, ObstacleAlertStatus.danger);

          testNow = testNow.add(const Duration(milliseconds: 500));
          await tester.pump(const Duration(milliseconds: 500));
          expect(testController.state.status, ObstacleAlertStatus.unknown);
          expect(
            testController.state.unknownReason,
            ObstacleUnknownReason.staleReading,
          );
        } finally {
          testController.dispose();
          await testSource.dispose();
        }
      },
    );

    testWidgets(
      '2a. future-stamped clear without prior reading stays unknown and leaves watermark unset',
      (tester) async {
        final testSource = FakeObstacleTelemetrySource();
        final testVoice = _RecordingVoiceFeedback();
        var testNow = DateTime.utc(2026, 12, 16, 17, 1);
        final testController = ObstacleAlertController(
          telemetryPort: testSource,
          voiceFeedback: testVoice,
          staleAfter: const Duration(seconds: 3),
          clock: () => testNow,
        );

        try {
          testSource.emitConnection(true);
          await tester.pump();

          // Deliver future-stamped clear (T+60s) at clock T.
          testSource.emitReading(
            ObstacleReading(
              distanceMeters:
                  FakeObstacleTelemetrySource.testClearDistanceMeters,
              level: ObstacleWarningLevel.clear,
              receivedAt: testNow.add(const Duration(seconds: 60)),
              isSimulated: true,
            ),
          );
          await tester.pump();

          expect(testController.state.status, ObstacleAlertStatus.unknown);
          expect(
            testController.state.unknownReason,
            ObstacleUnknownReason.invalidReading,
          );
          expect(testController.state.latestValidReading, isNull);

          // Valid reading stamped T+1s arriving at T+1s must still be accepted
          // (watermark was not polluted by T+60s).
          testNow = testNow.add(const Duration(seconds: 1));
          await tester.pump(const Duration(seconds: 1));
          testSource.emitReading(
            ObstacleReading(
              distanceMeters:
                  FakeObstacleTelemetrySource.testDangerDistanceMeters,
              level: ObstacleWarningLevel.danger,
              receivedAt: testNow,
              isSimulated: true,
            ),
          );
          await tester.pump();

          expect(testController.state.status, ObstacleAlertStatus.danger);
          expect(
            testController.state.latestValidReading?.distanceMeters,
            FakeObstacleTelemetrySource.testDangerDistanceMeters,
          );
        } finally {
          testController.dispose();
          await testSource.dispose();
        }
      },
    );

    testWidgets(
      '2b. future-stamped clear during active danger neither overrides state, extends timer, nor pollutes watermark',
      (tester) async {
        final testSource = FakeObstacleTelemetrySource();
        final testVoice = _RecordingVoiceFeedback();
        var testNow = DateTime.utc(2026, 12, 16, 17, 2);
        final testController = ObstacleAlertController(
          telemetryPort: testSource,
          voiceFeedback: testVoice,
          staleAfter: const Duration(seconds: 3),
          clock: () => testNow,
        );

        try {
          testSource.emitConnection(true);
          await tester.pump();

          // Establish trustworthy danger at T+1s (timer expires at T+4s).
          testNow = testNow.add(const Duration(seconds: 1));
          await tester.pump(const Duration(seconds: 1));
          final dangerAt = testNow;
          testSource.emitReading(
            ObstacleReading(
              distanceMeters:
                  FakeObstacleTelemetrySource.testDangerDistanceMeters,
              level: ObstacleWarningLevel.danger,
              receivedAt: dangerAt,
              isSimulated: true,
            ),
          );
          await tester.pump();
          expect(testController.state.status, ObstacleAlertStatus.danger);

          // At T+2s deliver future-stamped clear (T+60s).
          testNow = testNow.add(const Duration(seconds: 1));
          await tester.pump(const Duration(seconds: 1));
          testSource.emitReading(
            ObstacleReading(
              distanceMeters:
                  FakeObstacleTelemetrySource.testClearDistanceMeters,
              level: ObstacleWarningLevel.clear,
              receivedAt: dangerAt.add(const Duration(seconds: 59)),
              isSimulated: true,
            ),
          );
          await tester.pump();

          expect(testController.state.status, ObstacleAlertStatus.danger);

          // Valid update at T+2s arrives -> accepted because watermark remained T+1s.
          testSource.emitReading(
            ObstacleReading(
              distanceMeters:
                  FakeObstacleTelemetrySource.testCautionDistanceMeters,
              level: ObstacleWarningLevel.caution,
              receivedAt: testNow,
              isSimulated: true,
            ),
          );
          await tester.pump();
          expect(testController.state.status, ObstacleAlertStatus.caution);

          // Verify a second future clear (at T+2.5s) does NOT extend the T+2s+3s timer.
          testNow = testNow.add(const Duration(milliseconds: 500));
          await tester.pump(const Duration(milliseconds: 500));
          testSource.emitReading(
            ObstacleReading(
              distanceMeters:
                  FakeObstacleTelemetrySource.testClearDistanceMeters,
              level: ObstacleWarningLevel.clear,
              receivedAt: dangerAt.add(const Duration(seconds: 59)),
              isSimulated: true,
            ),
          );
          await tester.pump();
          expect(testController.state.status, ObstacleAlertStatus.caution);

          // At T+5s (3.0s after T+2s, before T+2.5s + 3s) caution must expire.
          testNow = testNow.add(const Duration(milliseconds: 2500));
          await tester.pump(const Duration(milliseconds: 2500));
          expect(testController.state.status, ObstacleAlertStatus.unknown);
          expect(
            testController.state.unknownReason,
            ObstacleUnknownReason.staleReading,
          );
        } finally {
          testController.dispose();
          await testSource.dispose();
        }
      },
    );

    testWidgets(
      '3. prior-session young clear arriving after disconnect and reconnect is discarded',
      (tester) async {
        final testSource = FakeObstacleTelemetrySource();
        final testVoice = _RecordingVoiceFeedback();
        var testNow = DateTime.utc(2026, 12, 16, 17, 3);
        final testController = ObstacleAlertController(
          telemetryPort: testSource,
          voiceFeedback: testVoice,
          staleAfter: const Duration(seconds: 3),
          clock: () => testNow,
        );

        try {
          testSource.emitConnection(true);
          await tester.pump();

          testNow = testNow.add(const Duration(seconds: 1));
          await tester.pump(const Duration(seconds: 1));
          final priorSessionStamp = testNow;
          testSource.emitReading(
            ObstacleReading(
              distanceMeters:
                  FakeObstacleTelemetrySource.testDangerDistanceMeters,
              level: ObstacleWarningLevel.danger,
              receivedAt: priorSessionStamp,
              isSimulated: true,
            ),
          );
          await tester.pump();
          expect(testController.state.status, ObstacleAlertStatus.danger);

          testNow = testNow.add(const Duration(milliseconds: 500));
          await tester.pump(const Duration(milliseconds: 500));
          testSource.emitConnection(false);
          await tester.pump();
          expect(testController.state.status, ObstacleAlertStatus.disconnected);

          testNow = testNow.add(const Duration(milliseconds: 500));
          await tester.pump(const Duration(milliseconds: 500));
          testSource.emitConnection(true);
          await tester.pump();
          expect(testController.state.status, ObstacleAlertStatus.unknown);
          expect(
            testController.state.unknownReason,
            ObstacleUnknownReason.awaitingReading,
          );

          // Still-young clear stamped T+1s (< connectedAt T+2s, age 1s < 3s) arrives.
          testSource.emitReading(
            ObstacleReading(
              distanceMeters:
                  FakeObstacleTelemetrySource.testClearDistanceMeters,
              level: ObstacleWarningLevel.clear,
              receivedAt: priorSessionStamp,
              isSimulated: true,
            ),
          );
          await tester.pump();

          expect(testController.state.status, ObstacleAlertStatus.unknown);
          expect(
            testController.state.unknownReason,
            ObstacleUnknownReason.awaitingReading,
          );
          expect(testController.state.latestValidReading, isNull);
        } finally {
          testController.dispose();
          await testSource.dispose();
        }
      },
    );
  });
}
