import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:et_smartglass/features/bluetooth/widgets/obstacle_alert_banner.dart';
import 'package:et_smartglass/features/development/glasses_simulator.dart';
import 'package:et_smartglass/features/development/performance_screen.dart';
import 'package:et_smartglass/features/settings/services/device_runtime.dart';

class SimulatorScreen extends StatefulWidget {
  final DeviceRuntime? runtime;

  const SimulatorScreen({super.key, this.runtime});

  @override
  State<SimulatorScreen> createState() => _SimulatorScreenState();
}

class _SimulatorScreenState extends State<SimulatorScreen> {
  late final _sim = GlassesSimulator(
    audibleVoice: widget.runtime?.voice,
    liveGlassesIdle: () => widget.runtime?.ble?.selected == null,
  );
  File? _still;
  bool _capturing = false;
  String? _error;
  bool _audioChanging = false;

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
      final still = await _sim.pressTempleButton();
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

  Future<void> _audible(bool enabled) async {
    setState(() => _audioChanging = true);
    try {
      await _sim.audible(enabled);
    } finally {
      if (mounted) setState(() => _audioChanging = false);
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
          listenable: Listenable.merge([
            _sim.ble,
            _sim.alerts,
            _sim.voice,
            _sim.walking,
          ]),
          builder: (context, _) => ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'Development only. Camera, Bluetooth, position and routing are simulated. Optional audio uses the phone speaker or selected output.',
              ),
              if (_sim.audio case final audio?)
                SwitchListTile(
                  title: const Text('Hear simulated speech'),
                  subtitle: const Text(
                    'Simulated speech is prefixed and yields to real alerts. It is muted while live glasses or other speech are active.',
                  ),
                  value: audio.enabled,
                  onChanged: _audioChanging ? null : _audible,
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
                        ? _sim.sensorFault
                        : null,
                    child: const Text('Simulate sensor fault'),
                  ),
                  OutlinedButton(
                    onPressed: _sim.alerts.state.isConnected
                        ? _sim.delayedClear
                        : null,
                    child: const Text('Deliver older simulated clear'),
                  ),
                  OutlinedButton(
                    onPressed: _sim.alerts.state.isConnected
                        ? _sim.duplicateReading
                        : null,
                    child: const Text('Repeat the last simulated reading'),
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
                    onPressed: () => _sim.voice.speak(
                      List.filled(
                        6,
                        'This is a simulated scene description for the speech interruption exercise.',
                      ).join(' '),
                    ),
                    child: const Text('Play simulated scene'),
                  ),
                  OutlinedButton(
                    onPressed: _sim.alerts.state.isConnected
                        ? () => _sim.sendLevel('danger', distance: 0.6)
                        : null,
                    child: const Text('Trigger simulated danger now'),
                  ),
                  OutlinedButton(
                    onPressed: _sim.audio?.enabled == true
                        ? null
                        : _sim.finishSpeech,
                    child: const Text('Complete playback'),
                  ),
                  OutlinedButton(
                    onPressed: _sim.voice.stop,
                    child: const Text('Stop simulated speech'),
                  ),
                ],
              ),
              Text(
                'Simulated playback: ${_sim.voice.activeUtterance?.text ?? 'Idle'}',
              ),
              if (_sim.audio?.mutedByLiveActivity == true)
                const Text(
                  'Simulated audio was muted while the live services were busy.',
                ),
              if (_sim.audio?.enabled != true)
                Text('Visual engine stop calls: ${_sim.engine.stopCount}'),
              OutlinedButton(
                onPressed: _capturing ? null : _sample,
                child: const Text('Press simulated temple button'),
              ),
              OutlinedButton(
                onPressed: _capturing ? null : () => _sample(fail: true),
                child: const Text('Simulate a failed still'),
              ),
              OutlinedButton(
                onPressed: () =>
                    _sim.walking.start(SimulatorWalkingFixture.destination),
                child: const Text('Start simulated walking route'),
              ),
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: () => _sim.walkingFixture.emit(reliable: false),
                    child: const Text('Simulate unreliable GPS'),
                  ),
                  OutlinedButton(
                    onPressed: () => _sim.walkingFixture.emit(atTurn: true),
                    child: const Text('Restore GPS at the turn'),
                  ),
                  OutlinedButton(
                    onPressed: () => setState(() {
                      _sim.walkingFixture.routingAvailable =
                          !_sim.walkingFixture.routingAvailable;
                    }),
                    child: Text(
                      _sim.walkingFixture.routingAvailable
                          ? 'Simulate routing network loss'
                          : 'Restore simulated routing network',
                    ),
                  ),
                ],
              ),
              Text(_sim.walking.instruction ?? _sim.walking.message),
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
