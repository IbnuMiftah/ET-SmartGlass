import 'dart:async';

import 'package:et_smartglass/core/constants/app_constants.dart';
import 'package:et_smartglass/features/voice/services/android_speech_engine.dart';
import 'package:et_smartglass/features/voice/services/speech_input_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('et_smartglass/android_speech');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    calls.clear();
  });

  test(
    'applies preferences and waits for each native completion before continuing',
    () async {
      final firstPlayback = Completer<void>();
      final engine = AndroidSpeechEngine(
        readPreference: (key) async {
          return key == AppConstants.prefTtsSpeed ? '0.7' : '1.5';
        },
      );
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        if (calls.length == 1) await firstPlayback.future;
        return null;
      });

      final speech = engine.speak('${'word ' * 900}last words');
      await pumpEventQueue();
      expect(calls.map((call) => call.method), ['speak']);
      expect(calls.first.arguments['rate'], 1.4);
      expect(calls.first.arguments['pitch'], 1.5);
      expect(
        (calls.first.arguments['text'] as String).length,
        lessThanOrEqualTo(4000),
      );
      firstPlayback.complete();
      await speech;
      expect(calls.map((call) => call.method), ['speak', 'speak']);
      expect(calls.last.arguments['text'], endsWith('last words'));
    },
  );

  test(
    'stop prevents pending preference loading from dispatching old speech',
    () async {
      final preferences = Completer<String?>();
      final engine = AndroidSpeechEngine(
        readPreference: (_) => preferences.future,
      );
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return null;
      });

      final speech = engine.speak('Cancelled scene');
      await engine.stop();
      preferences.complete(null);
      await speech;
      expect(calls.map((call) => call.method), ['stop']);
    },
  );

  test(
    'cached settings apply to the first native call and refresh on save',
    () async {
      var settings = (speed: 0.7, pitch: 1.5);
      final engine = AndroidSpeechEngine.cached(
        currentSettings: () => settings,
      );
      final firstSpeech = Completer<void>();
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        if (calls.length == 1) await firstSpeech.future;
        return null;
      });

      final warning = engine.speak('Obstacle ahead.');
      expect(calls.single.arguments['text'], 'Obstacle ahead.');
      expect(calls.single.arguments['rate'], 1.4);
      expect(calls.single.arguments['pitch'], 1.5);
      firstSpeech.complete();
      await warning;

      settings = (speed: 0.4, pitch: 1.0);
      await engine.speak('Updated voice settings.');
      expect(calls.last.arguments['rate'], 0.8);
      expect(calls.last.arguments['pitch'], 1.0);
    },
  );

  test('rejects phrases containing commands without executing them', () {
    expect(VoiceCommand.parse(' Describe! '), VoiceCommand.describe);
    expect(VoiceCommand.parse('ASK.'), VoiceCommand.ask);
    expect(VoiceCommand.parse('Read'), VoiceCommand.read);
    expect(VoiceCommand.parse('navigate'), VoiceCommand.navigate);
    expect(VoiceCommand.parse('STOP  SPEECH!'), VoiceCommand.stop);
    expect(VoiceCommand.parse('read me a story'), isNull);
    expect(VoiceCommand.parse('do not stop speech'), isNull);
  });
}
