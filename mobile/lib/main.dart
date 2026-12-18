import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:go_router/go_router.dart';
import 'core/router/app_router.dart';
import 'core/services/database_service.dart';
import 'core/theme/app_theme.dart';
import 'features/bluetooth/services/android_glasses_ble_transport.dart';
import 'features/bluetooth/services/glasses_ble_controller.dart';
import 'features/bluetooth/services/glasses_ble_profile.dart';
import 'features/bluetooth/services/obstacle_alert_controller.dart';
import 'features/camera/services/glasses_snapshot_client.dart';
import 'features/navigation/services/phone_walking_location.dart';
import 'features/navigation/services/valhalla_pedestrian_routes.dart';
import 'features/navigation/services/walking_navigation_controller.dart';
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

  final android = !kIsWeb && Platform.isAndroid;
  const cameraUrl = String.fromEnvironment('GLASSES_SNAPSHOT_URL');
  GlassesSnapshotClient? glassesCamera;
  if (!kIsWeb && cameraUrl.isNotEmpty) {
    try {
      glassesCamera = GlassesSnapshotClient(Uri.parse(cameraUrl));
    } on FormatException catch (error) {
      debugPrint('Invalid glasses camera URL: ${error.message}');
    } on ArgumentError catch (error) {
      debugPrint('Invalid glasses camera URL: ${error.message}');
    }
  }

  final voice = android
      ? VoiceFeedbackService(
          engine: AndroidSpeechEngine(
            readPreference: DatabaseService.instance.getPreference,
          ),
        )
      : null;
  final voiceInput = android ? SpeechInputService() : null;

  const routingUrl = String.fromEnvironment('PEDESTRIAN_ROUTE_URL');
  WalkingNavigationController Function()? createNavigationController;
  if (routingUrl.isNotEmpty && android) {
    try {
      final routes = ValhallaPedestrianRoutes(Uri.parse(routingUrl));
      createNavigationController = () => WalkingNavigationController(
        location: const PhoneWalkingLocation(),
        routes: routes,
        voice: voice,
      );
    } on FormatException catch (error) {
      debugPrint('Invalid pedestrian route URL: ${error.message}');
    } on ArgumentError catch (error) {
      debugPrint('Invalid pedestrian route URL: ${error.message}');
    }
  }

  const bleDefinition = String.fromEnvironment('GLASSES_BLE_PROFILE');
  GlassesBleController? glassesBle;
  ObstacleAlertController? obstacleAlerts;
  if (bleDefinition.isNotEmpty && android) {
    try {
      final profile = GlassesBleProfile.fromJson(bleDefinition);
      glassesBle = GlassesBleController(
        transport: AndroidGlassesBleTransport(profile),
        voice: voice,
        profile: profile,
      );
      obstacleAlerts = voice == null
          ? ObstacleAlertController(telemetryPort: glassesBle)
          : ObstacleAlertController.withSharedVoice(
              telemetryPort: glassesBle,
              voiceService: voice,
            );
    } on FormatException catch (error) {
      debugPrint('Invalid glasses BLE profile: ${error.message}');
    }
  }

  runApp(
    ETSmartGlassApp(
      highContrastNotifier: highContrastNotifier,
      router: createAppRouter(
        highContrastNotifier: highContrastNotifier,
        glassesCamera: glassesCamera,
        voice: voice,
        voiceInput: voiceInput,
        createNavigationController: createNavigationController,
        glassesBle: glassesBle,
        obstacleAlerts: obstacleAlerts,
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
