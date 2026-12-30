import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:go_router/go_router.dart';
import 'core/router/app_router.dart';
import 'core/constants/app_constants.dart';
import 'core/services/database_service.dart';
import 'core/services/performance_metrics.dart';
import 'features/development/performance_screen.dart'
    show developmentToolsEnabled;
import 'core/theme/app_theme.dart';
import 'features/settings/services/device_runtime.dart';
import 'features/settings/services/device_settings.dart';
import 'features/voice/models/speech_preferences.dart';
import 'features/voice/services/android_speech_engine.dart';
import 'features/voice/services/speech_input_service.dart';
import 'features/voice/services/voice_feedback_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final highContrastNotifier = ValueNotifier<bool>(false);
  final largeTextNotifier = ValueNotifier<bool>(false);
  final voiceCueContext = ValueNotifier<bool>(false);
  try {
    highContrastNotifier.value = await DatabaseService.instance
        .isHighContrastEnabled();
    largeTextNotifier.value =
        await DatabaseService.instance.getPreference(
          AppConstants.prefLargeAppText,
        ) ==
        'true';
    voiceCueContext.value =
        await DatabaseService.instance.getPreference(
          AppConstants.prefVoiceCueContext,
        ) ==
        'true';
  } catch (e) {
    debugPrint('Startup preference load skipped: $e');
  }

  final android = !kIsWeb && Platform.isAndroid;
  var speechPlayback = (
    speed: SpeechPreferences.speedDefault,
    pitch: SpeechPreferences.pitchDefault,
  );
  if (android) {
    try {
      final preferences = await Future.wait([
        DatabaseService.instance.getPreference(AppConstants.prefTtsSpeed),
        DatabaseService.instance.getPreference(AppConstants.prefTtsPitch),
      ]);
      speechPlayback = (
        speed: SpeechPreferences.speed(preferences[0]),
        pitch: SpeechPreferences.pitch(preferences[1]),
      );
    } on Exception {
      debugPrint('Using default speech preferences.');
    }
  }
  final metrics = developmentToolsEnabled ? PerformanceMetrics() : null;
  final voice = android
      ? VoiceFeedbackService(
          metrics: metrics,
          cueContext: () => voiceCueContext.value,
          engine: AndroidSpeechEngine.cached(
            currentSettings: () => speechPlayback,
          ),
        )
      : null;
  final voiceInput = android ? SpeechInputService() : null;

  final runtime = DeviceRuntime(
    defaults: DeviceSettings.buildDefaults(),
    read: DatabaseService.instance.getPreference,
    write: DatabaseService.instance.setPreference,
    android: android,
    supportsCamera: !kIsWeb,
    voice: voice,
    metrics: metrics,
  );
  await runtime.load();

  runApp(
    ETSmartGlassApp(
      highContrastNotifier: highContrastNotifier,
      largeTextNotifier: largeTextNotifier,
      router: createAppRouter(
        highContrastNotifier: highContrastNotifier,
        largeTextNotifier: largeTextNotifier,
        voiceCueContext: voiceCueContext,
        onSpeechPreferencesSaved: (settings) => speechPlayback = settings,
        voice: voice,
        voiceInput: voiceInput,
        deviceRuntime: runtime,
      ),
    ),
  );
}

class ETSmartGlassApp extends StatelessWidget {
  final ValueNotifier<bool>? highContrastNotifier;
  final ValueNotifier<bool>? largeTextNotifier;
  final GoRouter? router;

  const ETSmartGlassApp({
    super.key,
    this.highContrastNotifier,
    this.largeTextNotifier,
    this.router,
  });

  @override
  Widget build(BuildContext context) {
    final activeRouter = router ?? appRouter;
    return ListenableBuilder(
      listenable: Listenable.merge([highContrastNotifier, largeTextNotifier]),
      builder: (_, _) => MaterialApp.router(
        title: 'ET-SmartGlass',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.themeFor(
          highContrast: highContrastNotifier?.value ?? false,
        ),
        routerConfig: activeRouter,
        builder: (context, child) {
          final content = child ?? const SizedBox.shrink();
          if (largeTextNotifier?.value != true) return content;
          final media = MediaQuery.of(context);
          return MediaQuery(
            data: media.copyWith(
              textScaler: media.textScaler.clamp(minScaleFactor: 1.25),
            ),
            child: content,
          );
        },
      ),
    );
  }
}
