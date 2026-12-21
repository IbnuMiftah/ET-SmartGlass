import 'dart:async';

import 'package:et_smartglass/features/voice/services/speech_input_service.dart';
import 'package:et_smartglass/features/voice/services/voice_feedback_service.dart';
import 'package:material_ui/material_ui.dart';

class VoiceGuideScreen extends StatefulWidget {
  final VoiceFeedbackService? voice;
  final ManagedVoiceInput? input;

  const VoiceGuideScreen({super.key, this.voice, this.input});

  @override
  State<VoiceGuideScreen> createState() => _VoiceGuideScreenState();
}

class _VoiceGuideScreenState extends State<VoiceGuideScreen> {
  static const _source = 'voice-guide';
  static const _steps = [
    (
      'Find a command',
      'From Home, tap Voice command, then say Describe, Ask, Read, Navigate, or Stop speech. You can also say Navigate to a place.',
    ),
    (
      'Practice a command',
      'Try saying Navigate to Addis Ababa University. Practice shows whether the phone recognized a command. It will not open a feature or search for the place.',
    ),
    (
      'Review and take control',
      'In Ask and Navigate, review and edit dictated text before sending it. To end app speech, use Stop speech. Adjust speech speed and display preferences in Settings.',
    ),
  ];

  int _step = 0;
  int _attempt = 0;
  bool _listening = false;
  String? _result;

  void _showStep(int step) {
    unawaited(widget.voice?.cancelBySource(_source));
    setState(() {
      _step = step;
      _result = null;
    });
  }

  Future<void> _practice() async {
    final input = widget.input;
    if (input == null) return;
    final attempt = ++_attempt;
    if (_listening) {
      await input.cancel();
      if (mounted && attempt == _attempt) setState(() => _listening = false);
      return;
    }
    setState(() {
      _listening = true;
      _result = null;
    });
    try {
      final voice = widget.voice;
      if (voice != null && !await voice.prepareForVoiceInput()) {
        throw const VoiceInputException(
          'Wait for the current alert to finish before practicing.',
        );
      }
      if (!mounted || _attempt != attempt) return;
      final command = input is SpokenCommandInput
          ? (await (input as SpokenCommandInput).listenForSpokenCommand())?.type
          : await input.listenForCommand();
      if (mounted && _attempt == attempt) {
        setState(
          () => _result = command == null
              ? 'No command was recognized. Try again.'
              : 'Recognized ${command.name}. Practice did not open the feature.',
        );
      }
    } on VoiceInputException catch (error) {
      if (mounted && _attempt == attempt) {
        setState(() => _result = error.message);
      }
    } finally {
      if (mounted && _attempt == attempt) setState(() => _listening = false);
    }
  }

  @override
  void dispose() {
    _attempt++;
    if (_listening) unawaited(widget.input?.cancel());
    unawaited(widget.voice?.cancelBySource(_source));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final (title, instruction) = _steps[_step];
    final voice = widget.voice;
    return Scaffold(
      appBar: AppBar(title: const Text('Voice guide')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Semantics(
              header: true,
              liveRegion: true,
              child: Text(
                'Step ${_step + 1} of ${_steps.length}. $title',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            const SizedBox(height: 12),
            Text(instruction),
            if (voice != null)
              OutlinedButton.icon(
                onPressed: _listening
                    ? null
                    : () => voice.enqueue(instruction, sourceKey: _source),
                icon: const Icon(Icons.volume_up_outlined),
                label: const Text('Read this step aloud'),
              ),
            if (_step == 1 && widget.input != null)
              OutlinedButton.icon(
                onPressed: _practice,
                icon: const Icon(Icons.mic_outlined),
                label: Text(
                  _listening ? 'Cancel practice' : 'Practice saying a command',
                ),
              ),
            if (_result case final result?)
              Semantics(liveRegion: true, child: Text(result)),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _listening
                  ? null
                  : _step == _steps.length - 1
                  ? () => Navigator.pop(context)
                  : () => _showStep(_step + 1),
              child: Text(
                _step == _steps.length - 1 ? 'Finish voice guide' : 'Next step',
              ),
            ),
            if (_step > 0)
              TextButton(
                onPressed: _listening ? null : () => _showStep(_step - 1),
                child: const Text('Previous step'),
              ),
          ],
        ),
      ),
    );
  }
}
