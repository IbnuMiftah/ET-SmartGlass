import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'core/router/app_router.dart';
import 'core/services/database_service.dart';
import 'core/theme/app_theme.dart';
import 'features/camera/services/glasses_snapshot_client.dart';
import 'features/voice/services/android_speech_engine.dart';
import 'features/voice/services/speech_input_service.dart';
import 'features/voice/services/voice_feedback_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final highContrastNotifier = ValueNotifier<bool>(false);
  try {
    highContrastNotifier.value = await DatabaseService.instance
        .isHighContrastEnabled();
  } catch (e) {
    debugPrint('Startup preference load skipped: $e');
  }

  const cameraUrl = String.fromEnvironment('GLASSES_SNAPSHOT_URL');
  GlassesSnapshotClient? glassesCamera;
  if (cameraUrl.isNotEmpty) {
    try {
      glassesCamera = GlassesSnapshotClient(Uri.parse(cameraUrl));
    } on FormatException catch (error) {
      debugPrint('Invalid glasses camera URL: ${error.message}');
    } on ArgumentError catch (error) {
      debugPrint('Invalid glasses camera URL: ${error.message}');
    }
  }

  final voice = Platform.isAndroid
      ? VoiceFeedbackService(
          engine: AndroidSpeechEngine(
            readPreference: DatabaseService.instance.getPreference,
          ),
        )
      : null;
  final voiceInput = Platform.isAndroid ? SpeechInputService() : null;

  runApp(
    ETSmartGlassApp(
      highContrastNotifier: highContrastNotifier,
      router: createAppRouter(
        highContrastNotifier: highContrastNotifier,
        glassesCamera: glassesCamera,
        voice: voice,
        voiceInput: voiceInput,
      ),
    ),
  );
}

class ETSmartGlassApp extends StatelessWidget {
  final ValueNotifier<bool>? highContrastNotifier;
  final GoRouter? router;

  const ETSmartGlassApp({super.key, this.highContrastNotifier, this.router});

  @override
  Widget build(BuildContext context) {
    final activeRouter = router ?? appRouter;
    final notifier = highContrastNotifier;

    if (notifier == null) {
      return MaterialApp.router(
        title: 'ET-SmartGlass',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.darkTheme,
        routerConfig: activeRouter,
      );
    }

    return ValueListenableBuilder<bool>(
      valueListenable: notifier,
      builder: (_, highContrast, _) {
        return MaterialApp.router(
          title: 'ET-SmartGlass',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.themeFor(highContrast: highContrast),
          routerConfig: activeRouter,
        );
      },
    );
  }
}
