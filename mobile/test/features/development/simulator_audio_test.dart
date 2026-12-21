import 'package:et_smartglass/features/development/glasses_simulator.dart';
import 'package:et_smartglass/features/development/simulator_audio.dart';
import 'package:et_smartglass/features/voice/models/voice_utterance.dart';
import 'package:et_smartglass/features/voice/services/speech_engine.dart';
import 'package:et_smartglass/features/voice/services/voice_feedback_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'audible simulations are opt-in and real alerts preempt them without a shared stop',
    () async {
      final output = FakeSpeechEngine();
      final live = VoiceFeedbackService(engine: output);
      final sim = GlassesSimulator(
        audibleVoice: live,
        liveGlassesIdle: () => true,
      );
      addTearDown(live.dispose);
      addTearDown(sim.dispose);

      await sim.connect();
      await pumpEventQueue();
      await sim.voice.speak('Visual scene.');
      expect(output.attemptedTexts, isEmpty);
      await sim.audible(true);
      await sim.voice.speak('Audible scene.');
      await pumpEventQueue();
      expect(output.activeText, 'Simulation. Audible scene.');

      sim.sendLevel('danger', distance: 0.6);
      await pumpEventQueue();
      expect(output.activeText, startsWith('Simulation. Danger'));
      expect(output.stopCount, 1);

      await live.enqueue(
        'Real safety warning.',
        priority: VoicePriority.safety,
      );
      await pumpEventQueue();
      expect(output.activeText, 'Real safety warning.');
      final stops = output.stopCount;
      await sim.audible(false);
      expect(output.activeText, 'Real safety warning.');
      expect(output.stopCount, stops);
    },
  );

  test(
    'live stop settles a simulator utterance; a busy or connected live system mutes later audio',
    () async {
      final output = FakeSpeechEngine();
      final live = VoiceFeedbackService(engine: output);
      addTearDown(live.dispose);
      var connected = false;
      final adapter = SimulatorAudio(
        live: live,
        visual: FakeSpeechEngine(),
        liveGlassesIdle: () => !connected,
      )..enabled = true;

      final speaking = adapter.speak('Pending simulated speech.');
      await pumpEventQueue();
      expect(output.activeText, 'Simulation. Pending simulated speech.');
      await live.stop();
      await speaking;
      expect(live.isIdle, isTrue);

      connected = true;
      await adapter.speak('Blocked because live glasses are connected.');
      expect(adapter.mutedByLiveActivity, isTrue);
      expect(output.attemptedTexts, ['Simulation. Pending simulated speech.']);

      connected = false;
      await live.enqueue(
        'Live directions.',
        priority: VoicePriority.navigation,
      );
      await adapter.speak('Blocked because directions are playing.');
      expect(output.activeText, 'Live directions.');
    },
  );
}
