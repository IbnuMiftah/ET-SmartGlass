import 'dart:async';

import 'package:et_smartglass/core/services/integration_interfaces.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_to_text.dart';

enum VoiceCommand {
  describe,
  ask,
  read,
  navigate,
  stop;

  static final RegExp _negationPattern = RegExp(
    r"\b(not|no|never|dont|don't|cannot|can't)\b",
  );
  static final RegExp _leadInPattern = RegExp(r'^(please|open|go to|start)\s+');
  static const Map<String, VoiceCommand> _commands = {
    'describe': describe,
    'describe scene': describe,
    'describe surroundings': describe,
    'describe image': describe,
    'describe this': describe,
    'the scribe': describe,
    'ask': ask,
    'ask question': ask,
    'ask a question': ask,
    'read': read,
    'read text': read,
    'read this': read,
    'scan text': read,
    'navigate': navigate,
    'navigation': navigate,
    'directions': navigate,
    'get directions': navigate,
    'stop': stop,
    'stop speech': stop,
    'stop speaking': stop,
    'cancel speech': stop,
  };

  static VoiceCommand? parse(String transcript) {
    final normalized = transcript
        .toLowerCase()
        .trim()
        .replaceAll(RegExp(r'[.!?,;:]+$'), '')
        .replaceAll(RegExp(r'\s+'), ' ');
    if (normalized.isEmpty || _negationPattern.hasMatch(normalized)) {
      return null;
    }

    final direct = _commands[normalized];
    if (direct != null) return direct;

    final stripped = normalized.replaceFirst(_leadInPattern, '');
    if (stripped == normalized) return null;
    final candidate = _commands[stripped];
    if (candidate == stop && !normalized.startsWith('please ')) {
      return null;
    }
    return candidate;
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

class _ListenSession {
  final Completer<String?> completer = Completer<String?>();
  String? latestTranscript;
  bool cancelled = false;
  bool finishing = false;
}

/// One push-to-talk session at a time using the phone's installed recognizer.
class SpeechInputService implements ManagedVoiceInput, SpokenCommandInput {
  static const bool defaultOnDevice = bool.fromEnvironment(
    'STT_ON_DEVICE',
    defaultValue: true,
  );
  static const String _noSpeechMessage = 'No speech was recognized. Try again.';

  final SpeechToText _speech;
  final bool onDevice;
  final String localeId;
  final Duration sessionTimeout;
  _ListenSession? _current;
  Timer? _deadline;

  SpeechInputService({
    SpeechToText? speech,
    this.onDevice = defaultOnDevice,
    this.localeId = const String.fromEnvironment('STT_LOCALE'),
    this.sessionTimeout = const Duration(seconds: 25),
  }) : _speech = speech ?? SpeechToText();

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
    final session = _ListenSession();
    _current = session;
    _deadline = Timer(sessionTimeout, () => unawaited(_handleTimeout(session)));
    unawaited(_start(session, mode));
    return session.completer.future;
  }

  Future<void> _handleTimeout(_ListenSession session) async {
    if (!identical(_current, session)) return;
    final buffered = session.latestTranscript;
    if (buffered != null) {
      _finish(session, text: buffered, stopRecognizer: true);
    } else {
      await cancel();
    }
  }

  Future<void> _start(_ListenSession session, ListenMode mode) async {
    void onSpeechError(SpeechRecognitionError error) {
      if (!identical(_current, session)) return;
      if (session.cancelled) {
        _finish(session);
        return;
      }
      if ((error.errorMsg == 'error_no_match' ||
              error.errorMsg == 'error_speech_timeout') &&
          session.latestTranscript != null) {
        _finish(session, text: session.latestTranscript, stopRecognizer: true);
        return;
      }
      _finish(
        session,
        error: _mapSpeechError(error.errorMsg),
        stopRecognizer: true,
      );
    }

    void onSpeechStatus(String status) {
      if (!identical(_current, session)) return;
      if (status != SpeechToText.doneStatus) return;
      if (session.cancelled) {
        _finish(session);
      } else if (session.latestTranscript != null) {
        _finish(session, text: session.latestTranscript);
      } else {
        _finish(session, error: const VoiceInputException(_noSpeechMessage));
      }
    }

    try {
      final ready = await _speech.initialize(
        onError: onSpeechError,
        onStatus: onSpeechStatus,
      );
      if (!identical(_current, session)) return;
      if (!ready) {
        _finish(
          session,
          error: const VoiceInputException(
            'Allow microphone access and install an on-device speech recognizer.',
          ),
        );
        return;
      }
      // SpeechToText.initialize returns early after first success without
      // updating stored callbacks, so rebind them for every session.
      _speech.errorListener = onSpeechError;
      _speech.statusListener = onSpeechStatus;

      if (_speech.isListening) {
        try {
          await _speech.cancel();
        } on Exception {
          // Best-effort reset before starting a fresh session.
        }
        if (!identical(_current, session)) return;
      }

      await _speech.listen(
        onResult: (result) {
          if (!identical(_current, session)) return;
          final words = result.recognizedWords.trim();
          if (mode == ListenMode.dictation && words.isNotEmpty) {
            session.latestTranscript = words;
          }
          if (!result.finalResult) return;

          if (words.isNotEmpty) {
            _finish(session, text: words, stopRecognizer: true);
          } else if (session.latestTranscript != null) {
            _finish(
              session,
              text: session.latestTranscript,
              stopRecognizer: true,
            );
          } else {
            _finish(
              session,
              error: const VoiceInputException(_noSpeechMessage),
              stopRecognizer: true,
            );
          }
        },
        listenOptions: SpeechListenOptions(
          onDevice: onDevice,
          localeId: localeId.trim().isEmpty ? null : localeId.trim(),
          partialResults: true,
          listenMode: mode,
          listenFor: const Duration(seconds: 18),
          pauseFor: const Duration(seconds: 3),
          cancelOnError: true,
        ),
      );
    } on Exception {
      if (identical(_current, session)) {
        _finish(
          session,
          error: const VoiceInputException(
            'Could not start the phone speech recognizer.',
          ),
          stopRecognizer: true,
        );
      }
    }
  }

  VoiceInputException _mapSpeechError(String errorMsg) {
    return VoiceInputException(switch (errorMsg) {
      'error_no_match' || 'error_speech_timeout' => _noSpeechMessage,
      'error_permission' => 'Microphone permission is required.',
      'error_network' || 'error_network_timeout' =>
        'Android reported a network error. Check offline speech recognition.',
      'error_audio_error' => 'Android could not capture microphone audio.',
      'error_busy' =>
        'Speech recognizer busy. Close other voice apps and retry.',
      'error_language_not_supported' || 'error_language_unavailable' =>
        'Speech input unavailable for ${localeId.isEmpty ? "the device language" : localeId}. Check the offline recognition pack.',
      'error_client' => 'Android recognition session failed. Try again.',
      'error_too_many_requests' =>
        'Too many recognition requests. Wait before retrying.',
      _ => 'Android speech recognition unavailable. Check the speech service.',
    });
  }

  void _finish(
    _ListenSession session, {
    String? text,
    VoiceInputException? error,
    bool stopRecognizer = false,
  }) {
    if (!identical(_current, session) ||
        session.finishing ||
        session.completer.isCompleted) {
      return;
    }
    session.finishing = true;
    _current = null;
    _deadline?.cancel();
    _deadline = null;

    if (stopRecognizer) {
      unawaited(_stopQuietly());
    }

    if (error != null) {
      session.completer.completeError(error);
    } else {
      final words = text?.trim();
      session.completer.complete(words == null || words.isEmpty ? null : words);
    }
  }

  Future<void> _stopQuietly() async {
    try {
      await _speech.stop();
    } on Exception {
      // Best-effort cleanup when finishing from a result or error.
    }
  }

  @override
  Future<void> cancel() async {
    final session = _current;
    if (session == null) return;
    session.cancelled = true;
    _finish(session);
    try {
      await _speech.cancel();
    } on Exception {
      // The session has already been released for the screen.
    }
  }
}
