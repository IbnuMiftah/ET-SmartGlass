import 'dart:io';

import 'package:et_smartglass/core/utils/image_utils.dart';
import 'package:et_smartglass/features/ai_assistant/services/offline_scene_description.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('et_smartglass/offline_scene');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final image = ValidatedImageFile(
    file: File('/local/photo.jpg'),
    format: SupportedImageFormat.jpeg,
    filename: 'photo.jpg',
    sizeBytes: 10,
  );

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('Analyzes a single file path and bounds the spoken result', () async {
    final requests = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      requests.add(call);
      return {
        'labels': ['Building', ' Tree ', 'building', 'unbounded'],
        'text': 'ROOM \n ${List.filled(150, 'A').join()}',
      };
    });

    final scene = await const AndroidOfflineSceneDescription().describe(image);
    expect(requests.single.method, 'describe');
    expect(requests.single.arguments, {'path': '/local/photo.jpg'});
    expect(scene.labels, ['building', 'tree']);
    expect(scene.text.length, 121);
    expect(
      scene.spokenDescription,
      startsWith('This photo may show: building, tree. Possible text: ROOM A'),
    );
    expect(scene.spokenDescription, endsWith('…'));
  });

  test('An empty result expresses uncertainty', () async {
    messenger.setMockMethodCallHandler(channel, (_) async => {'labels': []});
    final scene = await const AndroidOfflineSceneDescription().describe(image);
    expect(scene.spokenDescription, contains('could not identify'));
  });
}
