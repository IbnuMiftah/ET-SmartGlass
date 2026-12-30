import 'dart:typed_data';

import 'package:et_smartglass/models/obstacle_telemetry.dart';

enum Esp32RangeHealth { starting, valid, noReturn, fault }

class Esp32GlassesFrame {
  static const byteCount = 18;

  final int bootId;
  final int sequence;
  final int sentAtMs;
  final int buttonCount;
  final int? distanceMm;
  final int? pitchHundredths;
  final ObstacleWarningLevel? warning;
  final Esp32RangeHealth health;

  const Esp32GlassesFrame._({
    required this.bootId,
    required this.sequence,
    required this.sentAtMs,
    required this.buttonCount,
    required this.distanceMm,
    required this.pitchHundredths,
    required this.warning,
    required this.health,
  });

  factory Esp32GlassesFrame.decode(List<int> bytes) {
    if (bytes.length != byteCount ||
        bytes.first != 1 ||
        bytes.any((byte) => byte < 0 || byte > 255)) {
      throw const FormatException('Unrecognized ESP32 glasses frame.');
    }
    final data = ByteData.sublistView(Uint8List.fromList(bytes));
    final flags = data.getUint8(1);
    final warning = flags & 3;
    final health = Esp32RangeHealth.values[(flags >> 2) & 3];
    final validRange = health == Esp32RangeHealth.valid;
    final pitchValid = (flags & 0x10) != 0;
    final distance = data.getUint16(4, Endian.little);
    final pitch = data.getInt16(6, Endian.little);
    if ((flags & 0xe0) != 0 ||
        (validRange
            ? warning == 0 ||
                  distance < 30 ||
                  distance > 2000 ||
                  (distance <= 650 && warning != 3) ||
                  (distance <= 1200 && warning == 1)
            : warning != 0 || distance != 0xffff) ||
        (pitchValid ? pitch.abs() > 9000 : pitch != -32768)) {
      throw const FormatException('Invalid ESP32 sensor status.');
    }
    return Esp32GlassesFrame._(
      bootId: data.getUint32(10, Endian.little),
      sequence: data.getUint16(2, Endian.little),
      sentAtMs: data.getUint32(14, Endian.little),
      buttonCount: data.getUint16(8, Endian.little),
      distanceMm: validRange ? distance : null,
      pitchHundredths: pitchValid ? pitch : null,
      warning: validRange ? ObstacleWarningLevel.values[warning - 1] : null,
      health: health,
    );
  }
}

/// Identifies recent notifications within a single BLE connection.
class Esp32NotificationWindow {
  static const _maximumDelayMs = 450;
  Esp32GlassesFrame? _previous;
  int _receivedAt = 0;
  int _delayMs = 0;

  ({bool current, bool shutter}) accept(
    Esp32GlassesFrame frame,
    int receivedAtMs,
  ) {
    final previous = _previous;
    if (previous == null) {
      _previous = frame;
      _receivedAt = receivedAtMs;
      return (current: true, shutter: false);
    }
    final sequenceGap = (frame.sequence - previous.sequence) & 0xffff;
    final sentGap = (frame.sentAtMs - previous.sentAtMs) & 0xffffffff;
    if (frame.bootId != previous.bootId ||
        sequenceGap == 0 ||
        sequenceGap >= 0x8000 ||
        sentGap == 0 ||
        sentGap >= 0x80000000) {
      return (current: false, shutter: false);
    }
    final receivedGap = receivedAtMs - _receivedAt;
    final updatedDelay = _delayMs + receivedGap - sentGap;
    _delayMs = updatedDelay < 0 ? 0 : updatedDelay;
    _previous = frame;
    _receivedAt = receivedAtMs;
    final current = receivedGap >= 0 && _delayMs <= _maximumDelayMs;
    final buttonGap = (frame.buttonCount - previous.buttonCount) & 0xffff;
    return (
      current: current,
      shutter:
          current &&
          buttonGap == 1 &&
          sentGap <= _maximumDelayMs &&
          receivedGap >= 30,
    );
  }
}
