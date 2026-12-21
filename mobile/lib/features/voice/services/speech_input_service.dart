import 'dart:async';

import 'package:et_smartglass/core/services/integration_interfaces.dart';
import 'package:speech_to_text/speech_to_text.dart';

enum VoiceCommand {
  describe,
  ask,
  read,
  navigate,
  stop;

  static VoiceCommand? parse(String transcript) {
    return switch (transcript
        .toLowerCase()
        .trim()
        .replaceAll(RegExp(r'[.!?]+$'), '')
        .replaceAll(RegExp(r'\s+'), ' ')) {
      'describe' => describe,
      'ask' => ask,
      'read' => read,
      'navigate' => navigate,
      'stop' || 'stop speech' => stop,
      _ => null,
    };
  }
}

class SpokenCommand {
  final VoiceCommand type;
  final String? destination;

  const SpokenCommand(this.type, {this.destination});

  static SpokenCommand? parse(String transcript) {
    final simple = VoiceCommand.parse(transcript);
    if (simple != null) return SpokenCommand(simple);
    final phrase = transcript.trim().replaceFirst(RegExp(r'[!?]+$'), '').trim();
    final match = RegExp(
      r'^navigate\s+to\s+(.+)$',
      caseSensitive: false,
    ).firstMatch(phrase);
    final place = match?.group(1)?.trim();
    if (place == null || place.isEmpty || place.length > 120) return null;
    return SpokenCommand(VoiceCommand.navigate, destination: place);
  }
}

abstract interface class SpokenCommandInput {
  Future<SpokenCommand?> listenForSpokenCommand();
}

class VoiceInputException implements Exception {
  final String message;

  const VoiceInputException(this.message);
}

abstract interface class ManagedVoiceInput implements VoiceInputPort {
  Future<VoiceCommand?> listenForCommand();
  Future<void> cancel();
}

/// One push-to-talk session at a time using the phone's installed recognizer.
class SpeechInputService implements ManagedVoiceInput, SpokenCommandInput {
  final SpeechToText _speech;
  Completer<String?>? _current;
  Timer? _deadline;

  SpeechInputService({SpeechToText? speech})
    : _speech = speech ?? SpeechToText();

  @override
  Future<String?> listenForQuestion() => _listen(ListenMode.dictation);

  @override
  Future<VoiceCommand?> listenForCommand() async =>
      (await listenForSpokenCommand())?.type;

  @override
  Future<SpokenCommand?> listenForSpokenCommand() async {
    final text = await _listen(ListenMode.confirmation);
    if (text == null) return null;
    final command = SpokenCommand.parse(text);
    if (command == null) {
      throw const VoiceInputException(
        'Say Describe, Ask, Read, Navigate, Navigate to a place, or Stop speech.',
      );
    }
    return command;
  }

  Future<String?> _listen(ListenMode mode) {
    if (_current != null) {
      return Future.error(
        const VoiceInputException('The microphone is already listening.'),
      );
    }
    final session = Completer<String?>();
    _current = session;
    _deadline = Timer(const Duration(seconds: 25), () => unawaited(cancel()));
    unawaited(_start(session, mode));
    return session.future;
  }

  Future<void> _start(Completer<String?> session, ListenMode mode) async {
    try {
      final ready = await _speech.initialize(
        onError: (error) => _finish(
          error: VoiceInputException(switch (error.errorMsg) {
            'error_no_match' ||
            'error_speech_timeout' => 'No speech was recognized. Try again.',
            'error_permission' => 'Microphone permission is required.',
            _ =>
              'Speech recognition is unavailable. Check the installed speech language.',
          }),
        ),
        onStatus: (status) {
          if (status == SpeechToText.doneStatus) _finish();
        },
      );
      if (!identical(_current, session)) return;
      if (!ready) {
        _finish(
          error: const VoiceInputException(
            'Allow microphone access and install an on-device speech recognizer.',
          ),
        );
        return;
      }
      await _speech.listen(
        onResult: (result) {
          if (identical(_current, session) && result.finalResult) {
            _finish(text: result.recognizedWords);
          }
        },
        listenOptions: SpeechListenOptions(
          onDevice: true,
          listenMode: mode,
          listenFor: const Duration(seconds: 18),
          pauseFor: const Duration(seconds: 3),
          cancelOnError: true,
        ),
      );
    } on Exception {
      if (identical(_current, session)) {
        _finish(
          error: const VoiceInputException(
            'Could not start the phone speech recognizer.',
          ),
        );
      }
    }
  }

  void _finish({String? text, VoiceInputException? error}) {
    final session = _current;
    if (session == null) return;
    _current = null;
    _deadline?.cancel();
    if (error != null) {
      session.completeError(error);
    } else {
      final words = text?.trim();
      session.complete(words == null || words.isEmpty ? null : words);
    }
  }

  @override
  Future<void> cancel() async {
    final session = _current;
    if (session == null) return;
    _finish();
    try {
      await _speech.cancel();
    } on Exception {
      // The session has already been released for the screen.
    }
  }
}
