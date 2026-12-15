import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:et_smartglass/core/services/integration_interfaces.dart';
import 'package:et_smartglass/features/voice/models/voice_utterance.dart';
import 'package:et_smartglass/features/voice/services/speech_engine.dart';

/// Centralized, offline-capable voice feedback queue implementing [VoiceFeedbackPort].
///
/// Enforces single-utterance non-overlapping playback, strict priority
/// preemption (`safety > navigation > scene`), stale-completion protection,
/// bounded queueing, and clean cancellation on [stop] / [dispose].
class VoiceFeedbackService extends ChangeNotifier implements VoiceFeedbackPort {
  final SpeechEngine _engine;

  /// Maximum number of queued utterances waiting behind active speech.
  final int maxQueueLength;

  final DateTime Function() _clock;
  final List<VoiceUtterance> _pending = <VoiceUtterance>[];

  VoiceUtterance? _activeUtterance;
  int _generation = 0;
  int _preemptToken = 0;
  int _nextId = 0;
  bool _stoppingForPreemption = false;
  bool _disposed = false;
  Object? _lastError;

  VoiceFeedbackService({
    required this._engine,
    this.maxQueueLength = 10,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    if (maxQueueLength < 1) {
      throw ArgumentError.value(
        maxQueueLength,
        'maxQueueLength',
        'maxQueueLength must be at least 1.',
      );
    }
  }

  /// Utterance currently playing on [_engine], or `null` when idle.
  VoiceUtterance? get activeUtterance => _activeUtterance;

  /// Snapshot of waiting utterances ordered by priority then FIFO arrival.
  List<VoiceUtterance> get pendingUtterances =>
      List<VoiceUtterance>.unmodifiable(_pending);

  /// Number of utterances currently waiting behind active playback.
  int get pendingCount => _pending.length;

  /// Whether an utterance is currently active on [_engine].
  bool get isSpeaking => _activeUtterance != null;

  /// Whether this service has been permanently disposed.
  bool get isDisposed => _disposed;

  /// Most recent error caught from [SpeechEngine.speak] or [SpeechEngine.stop].
  Object? get lastError => _lastError;

  @override
  Future<void> speak(String text) =>
      enqueue(text, priority: VoicePriority.scene);

  /// Queues trimmed [text] at [priority], preempting lower-priority active
  /// playback and dropping stale lower-priority queued items immediately.
  Future<void> enqueue(
    String text, {
    VoicePriority priority = VoicePriority.scene,
  }) async {
    if (_disposed) return;

    final trimmed = text.trim();
    if (trimmed.isEmpty) return;

    final utterance = VoiceUtterance(
      id: 'utt-${++_nextId}',
      text: trimmed,
      priority: priority,
      enqueuedAt: _clock(),
    );

    final active = _activeUtterance;
    final shouldPreempt = active != null && priority.outranks(active.priority);

    _enqueuePrioritized(utterance);

    if (shouldPreempt) {
      _generation++;
      _activeUtterance = null;
      _stoppingForPreemption = true;
      final token = ++_preemptToken;
      notifyListeners();

      await _stopEngineSafely();
      if (_disposed || token != _preemptToken) return;

      _stoppingForPreemption = false;
      _pump();
      return;
    }

    _pump();
  }

  @override
  Future<void> stop() async {
    if (_disposed) return;

    final changed = _activeUtterance != null || _pending.isNotEmpty;
    _pending.clear();
    _generation++;
    _preemptToken++;
    _stoppingForPreemption = false;
    _activeUtterance = null;
    if (changed) {
      notifyListeners();
    }
    await _stopEngineSafely();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _pending.clear();
    _generation++;
    _preemptToken++;
    _stoppingForPreemption = false;
    _activeUtterance = null;
    unawaited(_stopEngineSafely());
    super.dispose();
  }

  void _enqueuePrioritized(VoiceUtterance utterance) {
    _pending.removeWhere((item) => utterance.priority.outranks(item.priority));

    while (_pending.length >= maxQueueLength) {
      final lowestPriority = _pending.last.priority;
      if (lowestPriority.outranks(utterance.priority)) {
        return;
      }
      final oldestLowestIndex = _pending.indexWhere(
        (item) => item.priority == lowestPriority,
      );
      _pending.removeAt(oldestLowestIndex);
    }

    final insertIndex = _pending.indexWhere(
      (item) => utterance.priority.outranks(item.priority),
    );
    if (insertIndex == -1) {
      _pending.add(utterance);
    } else {
      _pending.insert(insertIndex, utterance);
    }
  }

  void _pump() {
    if (_disposed ||
        _stoppingForPreemption ||
        _activeUtterance != null ||
        _pending.isEmpty) {
      return;
    }

    final next = _pending.removeAt(0);
    final gen = ++_generation;
    _activeUtterance = next;
    notifyListeners();
    unawaited(_runUtterance(next, gen));
  }

  Future<void> _runUtterance(VoiceUtterance utterance, int gen) async {
    try {
      await _engine.speak(utterance.text);
    } catch (error) {
      _lastError = error;
      debugPrint('VoiceFeedbackService speech error: $error');
    } finally {
      if (!_disposed && gen == _generation) {
        _activeUtterance = null;
        notifyListeners();
        _pump();
      }
    }
  }

  Future<void> _stopEngineSafely() async {
    try {
      await _engine.stop();
    } catch (error) {
      _lastError = error;
      debugPrint('VoiceFeedbackService stop error: $error');
    }
  }
}
