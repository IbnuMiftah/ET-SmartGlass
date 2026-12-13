import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:et_smartglass/features/home/screens/home_screen.dart';

void main() {
  Widget buildHome() {
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(path: '/',          builder: (_, __) => const HomeScreen()),
        GoRoute(path: '/describe',  builder: (_, __) => const Scaffold(body: Text('Describe'))),
        GoRoute(path: '/ask',       builder: (_, __) => const Scaffold(body: Text('Ask'))),
        GoRoute(path: '/read',      builder: (_, __) => const Scaffold(body: Text('Read'))),
        GoRoute(path: '/navigation',builder: (_, __) => const Scaffold(body: Text('Navigate'))),
        GoRoute(path: '/camera',    builder: (_, __) => const Scaffold(body: Text('Camera'))),
        GoRoute(path: '/bluetooth', builder: (_, __) => const Scaffold(body: Text('Bluetooth'))),
        GoRoute(path: '/settings',  builder: (_, __) => const Scaffold(body: Text('Settings'))),
      ],
    );
    return MaterialApp.router(routerConfig: router);
  }

  testWidgets('home screen shows all five feature buttons', (tester) async {
    await tester.pumpWidget(buildHome());
    await tester.pumpAndSettle();

    expect(find.text('Describe'), findsOneWidget);
    expect(find.text('Ask'),      findsOneWidget);
    expect(find.text('Read'),     findsOneWidget);
    expect(find.text('Navigate'), findsOneWidget);
    expect(find.text('Camera'),   findsOneWidget);
  });

  testWidgets('app bar shows bluetooth and settings icons', (tester) async {
    await tester.pumpWidget(buildHome());
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.bluetooth), findsOneWidget);
    expect(find.byIcon(Icons.settings),  findsOneWidget);
  });

  testWidgets('app bar title is ET-SmartGlass', (tester) async {
    await tester.pumpWidget(buildHome());
    await tester.pumpAndSettle();

    expect(find.text('ET-SmartGlass'), findsOneWidget);
  });

  testWidgets('home screen shows prompt text', (tester) async {
    await tester.pumpWidget(buildHome());
    await tester.pumpAndSettle();

    expect(find.text('What would you like to do?'), findsOneWidget);
  });

  testWidgets('all feature buttons have correct icons', (tester) async {
    await tester.pumpWidget(buildHome());
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.visibility),     findsOneWidget); // Describe
    expect(find.byIcon(Icons.question_answer),findsOneWidget); // Ask
    expect(find.byIcon(Icons.text_fields),    findsOneWidget); // Read
    expect(find.byIcon(Icons.navigation),     findsOneWidget); // Navigate
    expect(find.byIcon(Icons.camera_alt),     findsOneWidget); // Camera
  });
}
