import 'package:et_smartglass/features/development/glasses_simulator.dart';
import 'package:et_smartglass/core/services/performance_metrics.dart';
import 'package:et_smartglass/features/bluetooth/services/glasses_ble_controller.dart';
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
      final first = await simulation.camera.captureSnapshot();
      addTearDown(() => simulation.camera.release(first));
      simulation.failNextStill();
      await expectLater(
        simulation.camera.captureSnapshot(),
        throwsA(isA<GlassesSnapshotException>()),
      );
      final second = await simulation.camera.captureSnapshot();
      addTearDown(() => simulation.camera.release(second));
      expect(await second.readAsBytes(), isNot(await first.readAsBytes()));
    },
  );
}
