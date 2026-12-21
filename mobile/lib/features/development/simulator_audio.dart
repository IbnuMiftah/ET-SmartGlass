import 'dart:async';

import 'package:et_smartglass/features/voice/services/speech_engine.dart';
import 'package:et_smartglass/features/voice/services/voice_feedback_service.dart';

/// Sends opted-in simulator speech through the live driver's queue as ordinary
/// speech. Simulated priorities apply inside the bench; actual navigation and
/// safety always outrank the audible result.
class SimulatorAudio implements SpeechEngine {
  static int _nextScope = 0;
  final VoiceFeedbackService live;
  final FakeSpeechEngine visual;
  final bool Function() liveGlassesIdle;
  final _source = 'simulated-voice-${++_nextScope}';
  Completer<void>? _audibleCompletion;
  bool enabled = false;
  bool mutedByLiveActivity = false;

  SimulatorAudio({
    required this.live,
    required this.visual,
    required this.liveGlassesIdle,
  });

  @override
  bool get isSimulated => !enabled;

  @override
  Future<void> speak(String text) async {
    if (!enabled) {
      mutedByLiveActivity = false;
      return visual.speak(text);
    }
    mutedByLiveActivity = !liveGlassesIdle() || !live.isIdle;
    if (mutedByLiveActivity) return;

    final completion = Completer<void>();
    _audibleCompletion = completion;
    var submitted = false;
    void check() {
      if (submitted &&
          !live.hasSpeechFromSource(_source) &&
          !completion.isCompleted) {
        completion.complete();
      }
    }

    live.addListener(check);
    try {
      await live.enqueue('Simulation. $text', sourceKey: _source);
      submitted = true;
      check();
      await completion.future;
    } finally {
      live.removeListener(check);
      if (identical(_audibleCompletion, completion)) _audibleCompletion = null;
    }
  }

  @override
  Future<void> stop() async {
    final completion = _audibleCompletion;
    if (completion == null) {
      await visual.stop();
      return;
    }
    await live.cancelBySource(_source);
    if (live.hasSpeechFromSource(_source)) {
      throw StateError('Simulated audio stop was not acknowledged.');
    }
    if (!completion.isCompleted) completion.complete();
  }
}
