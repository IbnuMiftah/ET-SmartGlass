import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';

enum PerformanceMetric {
  bleConnect('BLE connection', 'ms'),
  bleReconnect('BLE reconnect after loss', 'ms'),
  blePacketInterval('BLE packet interval', 'ms'),
  bleLinkBeforeLoss('BLE connection duration before link loss', 'ms'),
  cameraCapture('Camera capture and validation', 'ms'),
  voiceQueue('Voice queue to driver dispatch', 'ms'),
  safetyQueue('Safety queue to driver dispatch', 'ms'),
  voicePlayback('Voice driver completion', 'ms'),
  voiceStop('Voice stop acknowledgement', 'ms'),
  gpsAccuracy('Reported GPS accuracy', 'm'),
  gpsFixInterval('GPS fix interval', 'ms');

  final String label;
  final String unit;
  const PerformanceMetric(this.label, this.unit);
}

class PerformanceSample {
  final PerformanceMetric metric;
  final double value;
  final bool successful;

  const PerformanceSample(this.metric, this.value, this.successful);
}

/// Bounded in-memory diagnostics. The recorder accepts only fixed categories
/// and numbers, so no payloads, text, addresses or coordinates can enter it.
class PerformanceMetrics extends ChangeNotifier {
  final int maxSamples;
  final int Function() _micros;
  final Queue<PerformanceSample> _samples = Queue();
  bool _queued = false;
  bool _disposed = false;

  PerformanceMetrics({this.maxSamples = 200, int Function()? monotonicMicros})
    : assert(maxSamples > 0),
      _micros = monotonicMicros ?? _startClock();

  static int Function() _startClock() {
    final watch = Stopwatch()..start();
    return () => watch.elapsedMicroseconds;
  }

  int mark() => _micros();

  List<PerformanceSample> get samples => List.unmodifiable(_samples);

  void finish(
    PerformanceMetric metric,
    int? started, {
    bool successful = true,
  }) {
    if (started != null) {
      record(metric, (_micros() - started) / 1000, successful: successful);
    }
  }

  void record(
    PerformanceMetric metric,
    double value, {
    bool successful = true,
  }) {
    if (_disposed || !value.isFinite || value < 0) return;
    if (_samples.length == maxSamples) _samples.removeFirst();
    _samples.addLast(PerformanceSample(metric, value, successful));
    _report();
  }

  void clear() {
    _samples.clear();
    _report();
  }

  void _report() {
    if (_queued || _disposed) return;
    _queued = true;
    scheduleMicrotask(() {
      _queued = false;
      if (!_disposed) notifyListeners();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
