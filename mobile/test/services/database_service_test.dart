import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:et_smartglass/core/services/database_service.dart';

void main() {
  setUpAll(() {
    // Use in-memory SQLite for tests (no Android required)
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  tearDown(() async {
    await DatabaseService.instance.clearHistory();
  });

  group('DatabaseService — history', () {
    test('inserts and retrieves a history record', () async {
      await DatabaseService.instance.insertHistory(
        type: 'describe',
        result: 'A road with trees on both sides.',
      );
      final history = await DatabaseService.instance.getHistory();
      expect(history.length, 1);
      expect(history.first['type'],   'describe');
      expect(history.first['result'], 'A road with trees on both sides.');
    });

    test('inserts ask record with question input', () async {
      await DatabaseService.instance.insertHistory(
        type: 'ask',
        input: 'What colour is the sign?',
        result: 'The sign is red.',
      );
      final history = await DatabaseService.instance.getHistory();
      expect(history.first['input'],  'What colour is the sign?');
      expect(history.first['result'], 'The sign is red.');
    });

    test('clears all history records', () async {
      await DatabaseService.instance.insertHistory(type: 'read', result: 'STOP');
      await DatabaseService.instance.insertHistory(type: 'read', result: 'EXIT');
      await DatabaseService.instance.clearHistory();
      final history = await DatabaseService.instance.getHistory();
      expect(history.isEmpty, true);
    });

    test('returns records newest first', () async {
      await DatabaseService.instance.insertHistory(type: 'read', result: 'First');
      await Future.delayed(const Duration(milliseconds: 10));
      await DatabaseService.instance.insertHistory(type: 'read', result: 'Second');
      final history = await DatabaseService.instance.getHistory();
      expect(history.first['result'], 'Second');
    });
  });

  group('DatabaseService — preferences', () {
    test('reads default tts_speed preference', () async {
      final speed = await DatabaseService.instance.getPreference('tts_speed');
      expect(speed, '0.5');
    });

    test('updates and reads back a preference', () async {
      await DatabaseService.instance.setPreference('tts_speed', '0.8');
      final speed = await DatabaseService.instance.getPreference('tts_speed');
      expect(speed, '0.8');
    });

    test('returns null for unknown preference key', () async {
      final val = await DatabaseService.instance.getPreference('nonexistent_key');
      expect(val, isNull);
    });
  });
}
