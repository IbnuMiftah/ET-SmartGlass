import 'package:flutter/services.dart';
import 'package:et_smartglass/core/constants/app_constants.dart';
import 'package:et_smartglass/features/voice/services/speech_engine.dart';
import 'package:et_smartglass/features/voice/models/speech_preferences.dart';

/// Applies stored preferences and waits for the native completion of each chunk.
class AndroidSpeechEngine implements SpeechEngine {
  static const _channel = MethodChannel('et_smartglass/android_speech');
  static const _chunkLimit = 4000;

  final Future<String?> Function(String key)? _readPreference;
  final SpeechPlaybackSettings Function()? _currentSettings;
  int _generation = 0;

  AndroidSpeechEngine({
    required Future<String?> Function(String key) this._readPreference,
  }) : _currentSettings = null;

  AndroidSpeechEngine.cached({
    required SpeechPlaybackSettings Function() this._currentSettings,
  }) : _readPreference = null;

  @override
  bool get isSimulated => false;

  @override
  Future<void> speak(String text) async {
    final generation = ++_generation;
    final current = _currentSettings;
    final settings = current == null ? await _readStoredSettings() : current();
    for (final chunk in _chunks(text.trim())) {
      if (generation != _generation) return;
      await _channel.invokeMethod<void>('speak', {
        'text': chunk,
        'rate': settings.speed * 2,
        'pitch': settings.pitch,
      });
    }
  }

  Future<SpeechPlaybackSettings> _readStoredSettings() async {
    final read = _readPreference!;
    final preferences = await Future.wait([
      read(AppConstants.prefTtsSpeed),
      read(AppConstants.prefTtsPitch),
    ]);
    return (
      speed: SpeechPreferences.speed(preferences[0]),
      pitch: SpeechPreferences.pitch(preferences[1]),
    );
  }

  @override
  Future<void> stop() {
    _generation++;
    return _channel.invokeMethod<void>('stop');
  }

  Iterable<String> _chunks(String remaining) sync* {
    while (remaining.length > _chunkLimit) {
      final space = remaining.lastIndexOf(RegExp(r'\s'), _chunkLimit);
      var end = space > _chunkLimit ~/ 2 ? space : _chunkLimit;
      final unit = remaining.codeUnitAt(end - 1);
      if (unit >= 0xD800 && unit <= 0xDBFF) end--;
      yield remaining.substring(0, end);
      remaining = remaining.substring(end).trimLeft();
    }
    if (remaining.isNotEmpty) yield remaining;
  }
}
