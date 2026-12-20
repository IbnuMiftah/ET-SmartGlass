import 'package:et_smartglass/core/services/performance_metrics.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'monotonic measurements are bounded and listeners run after the operation',
    () async {
      var now = 0;
      final metrics = PerformanceMetrics(
        maxSamples: 2,
        monotonicMicros: () => now,
      );
      final samplesAtNotification = <int>[];
      metrics.addListener(
        () => samplesAtNotification.add(metrics.samples.length),
      );
      final start = metrics.mark();
      now = 1500;
      metrics.finish(PerformanceMetric.voiceStop, start, successful: false);
      expect(metrics.samples.single.value, 1.5);
      expect(metrics.samples.single.successful, isFalse);
      expect(samplesAtNotification, isEmpty);
      metrics.record(PerformanceMetric.gpsAccuracy, double.nan);
      metrics.record(PerformanceMetric.gpsAccuracy, 4.25);
      metrics.record(PerformanceMetric.cameraCapture, 25);
      expect(metrics.samples.map((row) => row.metric), [
        PerformanceMetric.gpsAccuracy,
        PerformanceMetric.cameraCapture,
      ]);
      await pumpEventQueue();
      expect(samplesAtNotification, [2]);
      metrics.clear();
      expect(metrics.samples, isEmpty);
      metrics.dispose();
      metrics.record(PerformanceMetric.voiceStop, 40);
      await pumpEventQueue();
      expect(metrics.samples, isEmpty);
      expect(samplesAtNotification, [2]);
    },
  );
}
