import 'package:material_ui/material_ui.dart';
import 'package:et_smartglass/features/development/performance_screen.dart';
import 'package:et_smartglass/features/development/simulator_screen.dart';
import 'package:et_smartglass/core/constants/app_constants.dart';
import 'package:et_smartglass/core/services/database_service.dart';
import 'package:et_smartglass/features/settings/screens/device_settings_screen.dart';
import 'package:et_smartglass/features/settings/services/device_runtime.dart';
import 'package:et_smartglass/features/voice/models/speech_preferences.dart';

class SettingsScreen extends StatefulWidget {
  final DatabaseService? databaseService;
  final ValueNotifier<bool>? highContrastNotifier;
  final ValueNotifier<bool>? largeTextNotifier;
  final ValueNotifier<bool>? voiceCueContext;
  final DeviceRuntime? deviceRuntime;
  final ValueChanged<SpeechPlaybackSettings>? onSpeechPreferencesSaved;

  const SettingsScreen({
    super.key,
    this.databaseService,
    this.highContrastNotifier,
    this.largeTextNotifier,
    this.voiceCueContext,
    this.deviceRuntime,
    this.onSpeechPreferencesSaved,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  DatabaseService get _db => widget.databaseService ?? DatabaseService.instance;

  double _ttsSpeed = 0.5;
  double _ttsPitch = 1.0;
  bool _highContrast = false;
  bool _largeText = false;
  bool _cueContext = false;
  bool _saveHistory = true;
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    final speed = await _db.getPreference(AppConstants.prefTtsSpeed);
    final pitch = await _db.getPreference(AppConstants.prefTtsPitch);
    final highContrast = await _db.getPreference(AppConstants.prefHighContrast);
    final largeText = await _db.getPreference(AppConstants.prefLargeAppText);
    final cueContext = await _db.getPreference(
      AppConstants.prefVoiceCueContext,
    );
    final history = await _db.getPreference(AppConstants.prefSaveHistory);
    if (!mounted) return;
    setState(() {
      _ttsSpeed = SpeechPreferences.speed(speed);
      _ttsPitch = SpeechPreferences.pitch(pitch);
      _highContrast = highContrast == 'true';
      _largeText = largeText == 'true';
      _cueContext = cueContext == 'true';
      _saveHistory = (history ?? 'true') == 'true';
      _loading = false;
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    final settings = widget;
    final speed = _ttsSpeed.toStringAsFixed(2);
    final pitch = _ttsPitch.toStringAsFixed(2);
    final highContrast = _highContrast;
    final largeText = _largeText;
    final cueContext = _cueContext;
    final saveHistory = _saveHistory;
    setState(() => _saving = true);
    try {
      await _db.setPreferences({
        AppConstants.prefTtsSpeed: speed,
        AppConstants.prefTtsPitch: pitch,
        AppConstants.prefHighContrast: highContrast.toString(),
        AppConstants.prefLargeAppText: largeText.toString(),
        AppConstants.prefVoiceCueContext: cueContext.toString(),
        AppConstants.prefSaveHistory: saveHistory.toString(),
      });
      settings.onSpeechPreferencesSaved?.call((
        speed: SpeechPreferences.speed(speed),
        pitch: SpeechPreferences.pitch(pitch),
      ));
      settings.voiceCueContext?.value = cueContext;
      settings.highContrastNotifier?.value = highContrast;
      settings.largeTextNotifier?.value = largeText;
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Settings saved.')));
      }
    } on Exception {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save settings. Try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _clearHistory() async {
    await _db.clearHistory();
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('History cleared.')));
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Semantics(
              label:
                  'Text-to-speech speed slider. Current value: ${_ttsSpeed.toStringAsFixed(1)}',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Speech Speed: ${_ttsSpeed.toStringAsFixed(1)}',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  Slider(
                    value: _ttsSpeed,
                    min: SpeechPreferences.minimumSpeed,
                    max: SpeechPreferences.maximumSpeed,
                    divisions: 9,
                    label: _ttsSpeed.toStringAsFixed(1),
                    onChanged: (v) => setState(() => _ttsSpeed = v),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Semantics(
              label:
                  'Text-to-speech pitch slider. Current value: ${_ttsPitch.toStringAsFixed(1)}',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Speech Pitch: ${_ttsPitch.toStringAsFixed(1)}',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  Slider(
                    value: _ttsPitch,
                    min: SpeechPreferences.minimumPitch,
                    max: SpeechPreferences.maximumPitch,
                    divisions: 15,
                    label: _ttsPitch.toStringAsFixed(1),
                    onChanged: (v) => setState(() => _ttsPitch = v),
                  ),
                ],
              ),
            ),
            SwitchListTile(
              title: const Text('More detail in spoken device status'),
              subtitle: const Text(
                'Adds context to connection notices. Safety warnings and navigation directions retain their full wording.',
              ),
              value: _cueContext,
              onChanged: (value) => setState(() => _cueContext = value),
            ),
            const SizedBox(height: 16),
            Semantics(
              label:
                  'High contrast mode toggle. Currently ${_highContrast ? "on" : "off"}',
              child: SwitchListTile(
                title: const Text(
                  'High Contrast',
                  style: TextStyle(fontSize: 18),
                ),
                subtitle: const Text('Use maximum contrast colors and borders'),
                value: _highContrast,
                onChanged: (v) => setState(() => _highContrast = v),
              ),
            ),
            SwitchListTile(
              title: const Text('Larger app text'),
              subtitle: const Text(
                'Keep the app text at least 25% larger. Higher system scaling still applies.',
              ),
              value: _largeText,
              onChanged: (value) => setState(() => _largeText = value),
            ),
            const SizedBox(height: 8),
            Semantics(
              label:
                  'Save history toggle. Currently ${_saveHistory ? "on" : "off"}',
              child: SwitchListTile(
                title: const Text(
                  'Save History',
                  style: TextStyle(fontSize: 18),
                ),
                subtitle: const Text(
                  'Store recent descriptions and readings locally',
                ),
                value: _saveHistory,
                onChanged: (v) => setState(() => _saveHistory = v),
              ),
            ),
            const SizedBox(height: 24),
            if (widget.deviceRuntime case final runtime?) ...[
              OutlinedButton(
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => DeviceSettingsScreen(runtime: runtime),
                  ),
                ),
                child: const Text('Device integration'),
              ),
              const SizedBox(height: 12),
            ],
            if (developmentToolsEnabled) ...[
              OutlinedButton(
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) =>
                        SimulatorScreen(runtime: widget.deviceRuntime),
                  ),
                ),
                child: const Text('Simulated glasses bench'),
              ),
              if (widget.deviceRuntime?.metrics case final metrics?)
                OutlinedButton(
                  onPressed: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) => PerformanceScreen(metrics: metrics),
                    ),
                  ),
                  child: const Text('Device performance'),
                ),
              const SizedBox(height: 12),
            ],
            ElevatedButton(
              onPressed: _saving ? null : _save,
              child: const Text('Save Settings'),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: _clearHistory,
              child: const Text('Clear History'),
            ),
          ],
        ),
      ),
    );
  }
}
