import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:et_smartglass/features/home/screens/home_screen.dart';
import 'package:et_smartglass/features/ai_assistant/screens/describe_screen.dart';
import 'package:et_smartglass/features/ai_assistant/screens/ask_screen.dart';
import 'package:et_smartglass/features/text_reader/screens/read_screen.dart';
import 'package:et_smartglass/features/camera/screens/camera_screen.dart';
import 'package:et_smartglass/features/navigation/screens/navigation_screen.dart';
import 'package:et_smartglass/features/bluetooth/screens/bluetooth_screen.dart';
import 'package:et_smartglass/features/settings/screens/settings_screen.dart';
import 'package:et_smartglass/core/constants/route_constants.dart';

final GoRouter appRouter = GoRouter(
  initialLocation: RouteConstants.home,
  debugLogDiagnostics: true,
  routes: [
    GoRoute(path: RouteConstants.home,       builder: (_, __) => const HomeScreen()),
    GoRoute(path: RouteConstants.describe,   builder: (_, __) => const DescribeScreen()),
    GoRoute(path: RouteConstants.ask,        builder: (_, __) => const AskScreen()),
    GoRoute(path: RouteConstants.read,       builder: (_, __) => const ReadScreen()),
    GoRoute(path: RouteConstants.camera,     builder: (_, __) => const CameraScreen()),
    GoRoute(path: RouteConstants.navigation, builder: (_, __) => const NavigationScreen()),
    GoRoute(path: RouteConstants.bluetooth,  builder: (_, __) => const BluetoothScreen()),
    GoRoute(path: RouteConstants.settings,   builder: (_, __) => const SettingsScreen()),
  ],
  errorBuilder: (context, state) => Scaffold(
    body: Center(child: Text('Page not found: ${state.uri}', style: const TextStyle(fontSize: 18))),
  ),
);
