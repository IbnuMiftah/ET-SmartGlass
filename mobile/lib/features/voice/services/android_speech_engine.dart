import 'package:flutter/services.dart';
import 'package:et_smartglass/core/constants/app_constants.dart';
import 'package:et_smartglass/features/voice/services/speech_engine.dart';
import 'package:et_smartglass/features/voice/models/speech_preferences.dart';

/// Applies stored preferences and waits for the native completion of each chunk.
class AndroidSpeechEngine implements SpeechEngine {
  static const _channel = MethodChannel('et_smartglass/android_speech');
  static const _chunkLimit = 4000;

  final Future<String?> Function(String key) readPreference;
  int _generation = 0;

  AndroidSpeechEngine({required this.readPreference});

  @override
  bool get isSimulated => false;

  @override
  Future<void> speak(String text) async {
    final generation = ++_generation;
    final preferences = await Future.wait([
      readPreference(AppConstants.prefTtsSpeed),
      readPreference(AppConstants.prefTtsPitch),
    ]);
    final rate = SpeechPreferences.speed(preferences[0]) * 2;
    final pitch = SpeechPreferences.pitch(preferences[1]);
    for (final chunk in _chunks(text.trim())) {
      if (generation != _generation) return;
      await _channel.invokeMethod<void>('speak', {
        'text': chunk,
        'rate': rate,
        'pitch': pitch,
      });
    }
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
