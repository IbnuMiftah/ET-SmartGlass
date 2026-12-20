import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:et_smartglass/features/bluetooth/widgets/obstacle_alert_banner.dart';
import 'package:et_smartglass/features/development/glasses_simulator.dart';
import 'package:et_smartglass/features/development/performance_screen.dart';

class SimulatorScreen extends StatefulWidget {
  const SimulatorScreen({super.key});

  @override
  State<SimulatorScreen> createState() => _SimulatorScreenState();
}

class _SimulatorScreenState extends State<SimulatorScreen> {
  final _sim = GlassesSimulator();
  File? _still;
  bool _capturing = false;
  String? _error;

  Future<void> _sample({bool fail = false}) async {
    final previous = _still;
    setState(() {
      _capturing = true;
      _still = null;
      _error = null;
    });
    try {
      if (previous != null) await _sim.camera.release(previous);
      if (fail) _sim.failNextStill();
      final still = await _sim.camera.captureSnapshot();
      if (!mounted) {
        await _sim.camera.release(still);
        return;
      }
      setState(() => _still = still);
    } on Exception {
      if (mounted) {
        setState(
          () => _error = 'Simulated camera capture failed. Try another still.',
        );
      }
    } finally {
      if (mounted) setState(() => _capturing = false);
    }
  }

  @override
  void dispose() {
    final still = _still;
    if (still != null) unawaited(_sim.camera.release(still));
    _sim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Simulated glasses bench'),
        actions: [
          IconButton(
            tooltip: 'Simulated performance',
            icon: const Icon(Icons.speed),
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) =>
                    PerformanceScreen(metrics: _sim.metrics, simulated: true),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([_sim.ble, _sim.alerts, _sim.voice]),
          builder: (context, _) => ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'Development only. Camera, Bluetooth and speech playback are simulated in this session.',
              ),
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: _sim.connect,
                    child: const Text('Connect or recover simulated link'),
                  ),
                  OutlinedButton(
                    onPressed: _sim.loseLink,
                    child: const Text('Lose simulated link'),
                  ),
                  OutlinedButton(
                    onPressed: _sim.ble.disconnect,
                    child: const Text('Disconnect simulation'),
                  ),
                ],
              ),
              Text(_sim.ble.message),
              ObstacleAlertBanner(state: _sim.alerts.state),
              if (_sim.ble.health?.batteryPercent case final battery?)
                Text('Simulated battery $battery%'),
              Wrap(
                spacing: 8,
                children: [
                  for (final (label, level, distance) in [
                    ('No proximity warning', 'clear', 3.0),
                    ('Caution', 'caution', 1.4),
                    ('Danger', 'danger', 0.6),
                  ])
                    OutlinedButton(
                      onPressed: _sim.alerts.state.isConnected
                          ? () => _sim.sendLevel(level, distance: distance)
                          : null,
                      child: Text(label),
                    ),
                  OutlinedButton(
                    onPressed: _sim.alerts.state.isConnected
                        ? _sim.invalidReading
                        : null,
                    child: const Text('Invalid reading'),
                  ),
                  OutlinedButton(
                    onPressed: _sim.alerts.state.isConnected
                        ? () => _sim.sendLevel('clear', battery: 8)
                        : null,
                    child: const Text('Low battery'),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: () =>
                        _sim.voice.speak('Simulated scene description.'),
                    child: const Text('Play simulated scene'),
                  ),
                  OutlinedButton(
                    onPressed: _sim.finishSpeech,
                    child: const Text('Complete playback'),
                  ),
                  OutlinedButton(
                    onPressed: _sim.voice.stop,
                    child: const Text('Stop simulated speech'),
                  ),
                ],
              ),
              Text('Simulated playback: ${_sim.engine.activeText ?? 'Idle'}'),
              Text('Engine stop calls: ${_sim.engine.stopCount}'),
              OutlinedButton(
                onPressed: _capturing ? null : _sample,
                child: const Text('Capture simulated still'),
              ),
              OutlinedButton(
                onPressed: _capturing ? null : () => _sample(fail: true),
                child: const Text('Simulate a failed still'),
              ),
              if (_error case final error?) Text(error),
              if (_still case final still?)
                Image.file(still, semanticLabel: 'Synthetic development image'),
            ],
          ),
        ),
      ),
    );
  }
}
