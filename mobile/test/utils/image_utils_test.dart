import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:et_smartglass/core/utils/image_utils.dart';
import 'package:et_smartglass/core/constants/app_constants.dart';

void main() {
  group('ImageUtils — size validation', () {
    test('returns true for file within size limit', () async {
      // Create a temporary file smaller than 5 MB
      final tempDir = Directory.systemTemp;
      final file = File('${tempDir.path}/test_small.jpg');
      await file.writeAsBytes(List.filled(1024 * 100, 0)); // 100 KB

      final result = await ImageUtils.isWithinSizeLimit(file);
      expect(result, true);

      await file.delete();
    });

    test('returns false for file exceeding size limit', () async {
      final tempDir = Directory.systemTemp;
      final file = File('${tempDir.path}/test_large.jpg');
      // Write just over 5 MB
      await file.writeAsBytes(List.filled(AppConstants.maxImageSizeBytes + 1, 0));

      final result = await ImageUtils.isWithinSizeLimit(file);
      expect(result, false);

      await file.delete();
    });

    test('returns exact limit as within size', () async {
      final tempDir = Directory.systemTemp;
      final file = File('${tempDir.path}/test_exact.jpg');
      await file.writeAsBytes(List.filled(AppConstants.maxImageSizeBytes, 0));

      final result = await ImageUtils.isWithinSizeLimit(file);
      expect(result, true);

      await file.delete();
    });
  });

  group('ImageUtils — readable size', () {
    test('formats bytes correctly', () async {
      final file = File('${Directory.systemTemp.path}/test_bytes.jpg');
      await file.writeAsBytes(List.filled(500, 0));
      expect(await ImageUtils.readableSize(file), '500 B');
      await file.delete();
    });

    test('formats kilobytes correctly', () async {
      final file = File('${Directory.systemTemp.path}/test_kb.jpg');
      await file.writeAsBytes(List.filled(2048, 0)); // 2 KB
      expect(await ImageUtils.readableSize(file), '2.0 KB');
      await file.delete();
    });

    test('formats megabytes correctly', () async {
      final file = File('${Directory.systemTemp.path}/test_mb.jpg');
      await file.writeAsBytes(List.filled(1024 * 1024 * 2, 0)); // 2 MB
      expect(await ImageUtils.readableSize(file), '2.0 MB');
      await file.delete();
    });
  });

  group('ImageUtils — toBytes', () {
    test('reads file bytes successfully', () async {
      final file = File('${Directory.systemTemp.path}/test_read.jpg');
      final content = [0xFF, 0xD8, 0xFF]; // JPEG magic bytes
      await file.writeAsBytes(content);

      final bytes = await ImageUtils.toBytes(file);
      expect(bytes, isNotNull);
      expect(bytes!.length, 3);

      await file.delete();
    });

    test('returns null for non-existent file', () async {
      final file = File('${Directory.systemTemp.path}/does_not_exist.jpg');
      final bytes = await ImageUtils.toBytes(file);
      expect(bytes, isNull);
    });
  });
}
