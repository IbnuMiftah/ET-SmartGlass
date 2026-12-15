import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:et_smartglass/core/constants/app_constants.dart';
import 'package:et_smartglass/core/services/database_service.dart';
import 'package:et_smartglass/core/services/integration_interfaces.dart';

/// Centralized Text-to-Speech manager implementing [VoiceFeedbackPort].
/// Reads AI descriptions, OCR text, navigation cues, and alerts without
/// overlapping audio. Coexists cleanly with Android TalkBack.
class TtsService implements VoiceFeedbackPort {
  TtsService._();
  static final TtsService instance = TtsService._();

  final FlutterTts _tts = FlutterTts();
  bool _initialized = false;
  bool _speaking = false;

  /// Initialize TTS engine with saved user preferences.
  Future<void> init() async {
    if (_initialized) return;

    final db = DatabaseService.instance;
    final speedStr = await db.getPreference(AppConstants.prefTtsSpeed);
    final pitchStr = await db.getPreference(AppConstants.prefTtsPitch);

    final speed = double.tryParse(speedStr ?? '0.5') ?? 0.5;
    final pitch = double.tryParse(pitchStr ?? '1.0') ?? 1.0;

    await _tts.setLanguage('en-US');
    await _tts.setSpeechRate(speed);
    await _tts.setPitch(pitch);
    await _tts.setVolume(1.0);

    // Pause TalkBack interference during speech
    await _tts.awaitSpeakCompletion(true);

    _tts.setStartHandler(() => _speaking = true);
    _tts.setCompletionHandler(() => _speaking = false);
    _tts.setErrorHandler((msg) {
      _speaking = false;
      debugPrint('TtsService error: $msg');
    });

    _initialized = true;
    debugPrint('TtsService: initialized (speed=$speed, pitch=$pitch)');
  }

  /// Speak [text] aloud. Stops any current speech first.
  @override
  Future<void> speak(String text) async {
    if (text.trim().isEmpty) return;
    await init();
    if (_speaking) await stop();
    await _tts.speak(text.trim());
  }

  /// Stop any ongoing speech immediately.
  @override
  Future<void> stop() async {
    await _tts.stop();
    _speaking = false;
  }

  /// Update speech rate (0.1 — 1.0) without reinitializing.
  Future<void> setSpeed(double speed) async {
    await init();
    await _tts.setSpeechRate(speed.clamp(0.1, 1.0));
  }

  /// Update speech pitch (0.5 — 2.0) without reinitializing.
  Future<void> setPitch(double pitch) async {
    await init();
    await _tts.setPitch(pitch.clamp(0.5, 2.0));
  }

  bool get isSpeaking => _speaking;
}
