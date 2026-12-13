import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:et_smartglass/core/constants/route_constants.dart';
import 'package:et_smartglass/core/services/api_service.dart';
import 'package:et_smartglass/core/services/database_service.dart';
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
}) {
  return GoRouter(
    initialLocation: RouteConstants.home,
    debugLogDiagnostics: kDebugMode,
    routes: [
      GoRoute(
        path: RouteConstants.home,
        builder: (_, __) => HomeScreen(apiService: apiService),
      ),
      GoRoute(
        path: RouteConstants.describe,
        builder: (_, __) => DescribeScreen(
          apiService: apiService,
          databaseService: databaseService,
        ),
      ),
      GoRoute(
        path: RouteConstants.ask,
        builder: (_, __) => AskScreen(
          apiService: apiService,
          databaseService: databaseService,
        ),
      ),
      GoRoute(
        path: RouteConstants.read,
        builder: (_, __) => ReadScreen(databaseService: databaseService),
      ),
      GoRoute(
        path: RouteConstants.camera,
        builder: (_, __) => const CameraScreen(),
      ),
      GoRoute(
        path: RouteConstants.navigation,
        builder: (_, __) => const NavigationScreen(),
      ),
      GoRoute(
        path: RouteConstants.bluetooth,
        builder: (_, __) => const BluetoothScreen(),
      ),
      GoRoute(
        path: RouteConstants.settings,
        builder: (_, __) => SettingsScreen(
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
