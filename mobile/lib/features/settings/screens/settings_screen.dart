import 'package:flutter/material.dart';
import 'package:et_smartglass/core/constants/app_constants.dart';
import 'package:et_smartglass/core/services/database_service.dart';
import 'package:et_smartglass/core/services/tts_service.dart';

class SettingsScreen extends StatefulWidget {
  final DatabaseService? databaseService;
  final ValueNotifier<bool>? highContrastNotifier;

  const SettingsScreen({
    super.key,
    this.databaseService,
    this.highContrastNotifier,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  DatabaseService get _db => widget.databaseService ?? DatabaseService.instance;

  double _ttsSpeed = 0.5;
  double _ttsPitch = 1.0;
  bool _highContrast = false;
  bool _saveHistory = true;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    final speed = await _db.getPreference(AppConstants.prefTtsSpeed);
    final pitch = await _db.getPreference(AppConstants.prefTtsPitch);
    final highContrast = await _db.getPreference(AppConstants.prefHighContrast);
    final history = await _db.getPreference(AppConstants.prefSaveHistory);
    if (!mounted) return;
    setState(() {
      _ttsSpeed = double.tryParse(speed ?? '0.5') ?? 0.5;
      _ttsPitch = double.tryParse(pitch ?? '1.0') ?? 1.0;
      _highContrast = (highContrast ?? 'false') == 'true';
      _saveHistory = (history ?? 'true') == 'true';
      _loading = false;
    });
  }

  Future<void> _save() async {
    await _db.setPreference(
      AppConstants.prefTtsSpeed,
      _ttsSpeed.toStringAsFixed(2),
    );
    await _db.setPreference(
      AppConstants.prefTtsPitch,
      _ttsPitch.toStringAsFixed(2),
    );
    await _db.setPreference(
      AppConstants.prefHighContrast,
      _highContrast.toString(),
    );
    await _db.setPreference(
      AppConstants.prefSaveHistory,
      _saveHistory.toString(),
    );
    widget.highContrastNotifier?.value = _highContrast;
    // Apply TTS changes immediately and confirm with voice
    await TtsService.instance.setSpeed(_ttsSpeed);
    await TtsService.instance.setPitch(_ttsPitch);
    await TtsService.instance.speak('Settings saved.');
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Settings saved.')),
    );
  }

  Future<void> _clearHistory() async {
    await _db.clearHistory();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('History cleared.')),
    );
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
                    min: 0.1,
                    max: 1.0,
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
                    min: 0.5,
                    max: 2.0,
                    divisions: 15,
                    label: _ttsPitch.toStringAsFixed(1),
                    onChanged: (v) => setState(() => _ttsPitch = v),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Semantics(
              label:
                  'High contrast mode toggle. Currently ${_highContrast ? "on" : "off"}',
              child: SwitchListTile(
                title: const Text('High Contrast', style: TextStyle(fontSize: 18)),
                subtitle: const Text('Use maximum contrast colors and borders'),
                value: _highContrast,
                onChanged: (v) => setState(() => _highContrast = v),
              ),
            ),
            const SizedBox(height: 8),
            Semantics(
              label:
                  'Save history toggle. Currently ${_saveHistory ? "on" : "off"}',
              child: SwitchListTile(
                title: const Text('Save History', style: TextStyle(fontSize: 18)),
                subtitle: const Text('Store recent descriptions and readings locally'),
                value: _saveHistory,
                onChanged: (v) => setState(() => _saveHistory = v),
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton(onPressed: _save, child: const Text('Save Settings')),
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
