import 'package:et_smartglass/features/development/glasses_simulator.dart';
import 'package:et_smartglass/core/services/performance_metrics.dart';
import 'package:et_smartglass/features/bluetooth/services/glasses_ble_controller.dart';
import 'package:et_smartglass/features/navigation/services/walking_navigation_controller.dart';
import 'package:et_smartglass/features/camera/services/glasses_snapshot_client.dart';
import 'package:et_smartglass/models/obstacle_telemetry.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'simulated live transitions use the real priority queue and wait for new telemetry on recovery',
    () async {
      final simulation = GlassesSimulator(retryDelay: Duration.zero);
      addTearDown(simulation.dispose);
      await simulation.connect();
      await pumpEventQueue();
      expect(
        simulation.alerts.state.unknownReason,
        ObstacleUnknownReason.awaitingReading,
      );
      expect(simulation.alerts.state.isSimulatedSource, isTrue);

      await simulation.voice.speak('Simulated scene');
      simulation.sendLevel('caution', distance: 1.4);
      await pumpEventQueue();
      expect(simulation.engine.stopCount, 1);
      expect(simulation.engine.activeText, contains('Caution'));
      simulation.finishSpeech();
      await pumpEventQueue();
      await simulation.voice.speak('Another simulated scene');
      simulation.sendLevel('danger', distance: 0.6);
      await pumpEventQueue();
      expect(simulation.engine.stopCount, 2);
      expect(simulation.engine.activeText, contains('Danger'));

      simulation.invalidReading();
      await pumpEventQueue();
      expect(
        simulation.alerts.state.unknownReason,
        ObstacleUnknownReason.invalidReading,
      );
      simulation.sendLevel('clear', battery: 8);
      await pumpEventQueue();
      expect(simulation.ble.health?.batteryPercent, 8);
      simulation.loseLink();
      await pumpEventQueue();
      expect(simulation.alerts.state.status, ObstacleAlertStatus.disconnected);
      expect(simulation.ble.phase, GlassesBlePhase.failed);
      await simulation.connect();
      await pumpEventQueue();
      expect(
        simulation.alerts.state.unknownReason,
        ObstacleUnknownReason.awaitingReading,
      );
      expect(simulation.ble.health, isNull);
      final measured = simulation.metrics.samples.map(
        (sample) => sample.metric,
      );
      expect(
        measured,
        containsAll([
          PerformanceMetric.bleConnect,
          PerformanceMetric.bleLinkBeforeLoss,
          PerformanceMetric.blePacketInterval,
          PerformanceMetric.safetyQueue,
          PerformanceMetric.voiceStop,
        ]),
      );
    },
  );

  test(
    'a new synthetic frame reaches the normal still validation without network',
    () async {
      final simulation = GlassesSimulator();
      addTearDown(simulation.dispose);
      final first = await simulation.pressTempleButton();
      addTearDown(() => simulation.camera.release(first));
      simulation.failNextStill();
      await expectLater(
        simulation.pressTempleButton(),
        throwsA(isA<GlassesSnapshotException>()),
      );
      final second = await simulation.pressTempleButton();
      addTearDown(() => simulation.camera.release(second));
      expect(await second.readAsBytes(), isNot(await first.readAsBytes()));
    },
  );

  test(
    'late reassurance and duplicate alerts cannot undo a warning; fault recovers from a fresh reading',
    () async {
      final simulation = GlassesSimulator(retryDelay: Duration.zero);
      addTearDown(simulation.dispose);
      await simulation.connect();
      await pumpEventQueue();
      simulation.sendLevel('danger', distance: .6);
      await pumpEventQueue();
      simulation.delayedClear();
      simulation.duplicateReading();
      await pumpEventQueue();
      expect(simulation.alerts.state.status, ObstacleAlertStatus.danger);
      expect(simulation.engine.attemptedTexts.single, startsWith('Danger'));

      simulation.sensorFault();
      await pumpEventQueue();
      expect(
        simulation.alerts.state.unknownReason,
        ObstacleUnknownReason.invalidReading,
      );
      simulation.sendLevel('caution', distance: 1.4);
      await pumpEventQueue();
      expect(simulation.alerts.state.status, ObstacleAlertStatus.caution);
    },
  );

  test(
    'walking fixture covers GPS loss and local provider failure with recovery',
    () async {
      final simulation = GlassesSimulator();
      addTearDown(simulation.dispose);
      await simulation.walking.start(SimulatorWalkingFixture.destination);
      expect(simulation.walking.status, WalkingStatus.guiding);
      simulation.walkingFixture.emit(reliable: false);
      await pumpEventQueue();
      expect(simulation.walking.status, WalkingStatus.paused);
      expect(simulation.walking.instruction, isNull);
      simulation.walkingFixture.emit(atTurn: true);
      await pumpEventQueue();
      expect(
        simulation.walking.instruction,
        'Turn right on the simulated path.',
      );

      simulation.walkingFixture.routingAvailable = false;
      await simulation.walking.start(SimulatorWalkingFixture.destination);
      expect(simulation.walking.status, WalkingStatus.noRoute);
      simulation.walkingFixture.routingAvailable = true;
      await simulation.walking.start(SimulatorWalkingFixture.destination);
      expect(simulation.walking.status, WalkingStatus.guiding);
    },
  );
}
