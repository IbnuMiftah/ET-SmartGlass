import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:et_smartglass/core/constants/route_constants.dart';
import 'package:et_smartglass/core/services/api_service.dart';
import 'package:et_smartglass/core/services/database_service.dart';
import 'package:et_smartglass/core/services/integration_interfaces.dart';
import 'package:et_smartglass/features/ai_assistant/screens/ask_screen.dart';
import 'package:et_smartglass/features/ai_assistant/screens/describe_screen.dart';
import 'package:et_smartglass/features/bluetooth/screens/bluetooth_screen.dart';
import 'package:et_smartglass/features/camera/screens/camera_screen.dart';
import 'package:et_smartglass/features/home/screens/home_screen.dart';
import 'package:et_smartglass/features/navigation/screens/navigation_screen.dart';
import 'package:et_smartglass/features/settings/screens/settings_screen.dart';
import 'package:et_smartglass/features/text_reader/screens/read_screen.dart';

GoRouter createAppRouter({
  ApiService? apiService,
  DatabaseService? databaseService,
  ValueNotifier<bool>? highContrastNotifier,
  CameraImageSource? glassesCamera,
}) {
  return GoRouter(
    initialLocation: RouteConstants.home,
    debugLogDiagnostics: kDebugMode,
    routes: [
      GoRoute(
        path: RouteConstants.home,
        builder: (_, _) => HomeScreen(apiService: apiService),
      ),
      GoRoute(
        path: RouteConstants.describe,
        builder: (_, _) => DescribeScreen(
          apiService: apiService,
          databaseService: databaseService,
          glassesCamera: glassesCamera,
        ),
      ),
      GoRoute(
        path: RouteConstants.ask,
        builder: (_, _) => AskScreen(
          apiService: apiService,
          databaseService: databaseService,
          glassesCamera: glassesCamera,
        ),
      ),
      GoRoute(
        path: RouteConstants.read,
        builder: (_, _) => ReadScreen(
          databaseService: databaseService,
          glassesCamera: glassesCamera,
        ),
      ),
      GoRoute(
        path: RouteConstants.camera,
        builder: (_, _) => CameraScreen(glassesCamera: glassesCamera),
      ),
      GoRoute(
        path: RouteConstants.navigation,
        builder: (_, _) => const NavigationScreen(),
      ),
      GoRoute(
        path: RouteConstants.bluetooth,
        builder: (_, _) => const BluetoothScreen(),
      ),
      GoRoute(
        path: RouteConstants.settings,
        builder: (_, _) => SettingsScreen(
          databaseService: databaseService,
          highContrastNotifier: highContrastNotifier,
        ),
      ),
    ],
    errorBuilder: (context, state) => Scaffold(
      body: Center(
        child: Text(
          'Page not found: ${state.uri}',
          style: const TextStyle(fontSize: 18),
        ),
      ),
    ),
  );
}

final GoRouter appRouter = createAppRouter();
