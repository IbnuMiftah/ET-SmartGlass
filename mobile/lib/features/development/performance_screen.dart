import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:et_smartglass/core/services/performance_metrics.dart';

const developmentToolsEnabled =
    kDebugMode && bool.fromEnvironment('GLASSES_DEV_TOOLS');

class PerformanceScreen extends StatelessWidget {
  final PerformanceMetrics metrics;
  final bool simulated;

  const PerformanceScreen({
    super.key,
    required this.metrics,
    this.simulated = false,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(simulated ? 'Simulated performance' : 'Device performance'),
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: metrics,
          builder: (_, _) {
            final samples = metrics.samples;
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  simulated
                      ? 'Simulated development timings'
                      : 'Development timings from this app session',
                ),
                if (samples.isEmpty)
                  const Text('Use a device feature to collect samples.'),
                for (final metric in PerformanceMetric.values)
                  if (samples
                          .where((sample) => sample.metric == metric)
                          .toList()
                      case final rows when rows.isNotEmpty)
                    _MetricSummary(metric: metric, rows: rows),
                TextButton(
                  onPressed: samples.isEmpty ? null : metrics.clear,
                  child: const Text('Clear measurements'),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _MetricSummary extends StatelessWidget {
  final PerformanceMetric metric;
  final List<PerformanceSample> rows;

  const _MetricSummary({required this.metric, required this.rows});

  @override
  Widget build(BuildContext context) {
    final values = rows.map((row) => row.value).toList()..sort();
    final median =
        (values[(values.length - 1) ~/ 2] + values[values.length ~/ 2]) / 2;
    final p95 = values[(values.length * .95).ceil() - 1];
    final failures = rows.where((row) => !row.successful).length;
    final rate = metric == PerformanceMetric.blePacketInterval && median > 0
        ? ' · ${(1000 / median).toStringAsFixed(1)} packets/s estimated'
        : '';
    return ListTile(
      title: Text(metric.label),
      subtitle: Text(
        '${rows.length} samples · ${median.toStringAsFixed(1)} ${metric.unit} median · '
        '${p95.toStringAsFixed(1)} ${metric.unit} p95$rate'
        '${failures > 0 ? ' · $failures unsuccessful' : ''}',
      ),
    );
  }
}
