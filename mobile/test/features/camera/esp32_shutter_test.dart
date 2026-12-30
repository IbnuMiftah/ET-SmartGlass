import 'dart:async';
import 'dart:io';

import 'package:et_smartglass/core/services/integration_interfaces.dart';
import 'package:et_smartglass/features/camera/screens/camera_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Camera implements CameraImageSource {
  int captures = 0;
  final snapshot = Completer<File?>();

  @override
  Future<File?> captureSnapshot() {
    captures++;
    return snapshot.future;
  }
}

void main() {
  testWidgets('Glasses shutter captures once on a visible foreground Camera', (
    tester,
  ) async {
    final shutter = StreamController<void>.broadcast(sync: true);
    final camera = _Camera();
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        home: CameraScreen(
          glassesCamera: camera,
          shutterEvents: shutter.stream,
        ),
      ),
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    shutter.add(null);
    expect(camera.captures, 0);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    unawaited(
      navigator.currentState!.push<void>(
        MaterialPageRoute(
          builder: (_) => const Scaffold(body: Text('Settings')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    shutter.add(null);
    expect(camera.captures, 0);

    navigator.currentState!.pop();
    await tester.pumpAndSettle();
    shutter.add(null);
    shutter.add(null);
    expect(camera.captures, 1);
    camera.snapshot.complete(null);
    await tester.pumpAndSettle();

    await tester.pumpWidget(const SizedBox());
    shutter.add(null);
    expect(camera.captures, 1);
    await shutter.close();
  });
}
