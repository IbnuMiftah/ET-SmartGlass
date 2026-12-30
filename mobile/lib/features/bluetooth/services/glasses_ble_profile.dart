import 'dart:convert';

import 'package:et_smartglass/features/bluetooth/services/esp32_glasses_frame.dart';
import 'package:et_smartglass/models/obstacle_telemetry.dart';

class GlassesDeviceHealth {
  final int? batteryPercent;
  final String? reportedStatus;
  final int? pitchDegrees;

  const GlassesDeviceHealth({
    this.batteryPercent,
    this.reportedStatus,
    this.pitchDegrees,
  });
}

class GlassesTelemetryPacket {
  final ObstacleReading reading;
  final GlassesDeviceHealth health;

  final Esp32GlassesFrame? esp32Frame;

  const GlassesTelemetryPacket(this.reading, this.health, {this.esp32Frame});
}

/// Configures GATT discovery and decoding for the selected telemetry profile.
class GlassesBleProfile {
  static const esp32PrototypeDefinition =
      '{"profile":"et-smartglass-esp32-v1"}';
  static const _esp32Prototype = GlassesBleProfile._(
    serviceUuid: '58ad2100-e5fc-4c70-8e88-5dbaa6f37090',
    characteristicUuid: '58ad2101-e5fc-4c70-8e88-5dbaa6f37090',
    warningField: '',
    levels: {},
    distanceField: null,
    metersPerUnit: 1,
    invalidDistanceValues: {},
    batteryField: null,
    healthField: null,
    sequenceField: null,
    faultHealthValues: {},
    isEsp32Prototype: true,
  );

  final bool isEsp32Prototype;
  final String serviceUuid;
  final String characteristicUuid;
  final String warningField;
  final Map<String, ObstacleWarningLevel> levels;
  final String? distanceField;
  final double metersPerUnit;
  final Set<num> invalidDistanceValues;
  final double? minimumDistanceMeters;
  final double? maximumDistanceMeters;
  final String? batteryField;
  final String? healthField;
  final String? sequenceField;
  final Set<String> faultHealthValues;

  const GlassesBleProfile._({
    required this.serviceUuid,
    required this.characteristicUuid,
    required this.warningField,
    required this.levels,
    required this.distanceField,
    required this.metersPerUnit,
    required this.invalidDistanceValues,
    this.minimumDistanceMeters,
    this.maximumDistanceMeters,
    this.isEsp32Prototype = false,
    required this.batteryField,
    required this.healthField,
    required this.sequenceField,
    required this.faultHealthValues,
  });

  factory GlassesBleProfile.fromJson(String definition) {
    final config = jsonDecode(definition);
    if (config is! Map<String, dynamic>) {
      throw const FormatException('A BLE profile must be an object.');
    }
    if (config.length == 1 && config['profile'] == 'et-smartglass-esp32-v1') {
      return _esp32Prototype;
    }
    final uuid = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
      caseSensitive: false,
    );

    String requiredField(String key) {
      final value = config[key];
      if (value is String && value.trim().isNotEmpty) return value.trim();
      throw FormatException('Missing BLE profile field $key.');
    }

    final service = requiredField('service');
    final characteristic = requiredField('characteristic');
    if (!uuid.hasMatch(service) || !uuid.hasMatch(characteristic)) {
      throw const FormatException(
        'Use full 128-bit service and characteristic UUIDs.',
      );
    }
    final codes = config['warningCodes'];
    if (codes is! Map<String, dynamic>) {
      throw const FormatException('Map the expected warning codes.');
    }
    final levels = <String, ObstacleWarningLevel>{};
    for (final MapEntry(:key, :value) in codes.entries) {
      final level = ObstacleWarningLevel.values.asNameMap()[value];
      if (key.isEmpty || level == null) {
        throw const FormatException('Unknown warning code mapping.');
      }
      levels[key] = level;
    }
    if (levels.values.toSet().length != ObstacleWarningLevel.values.length) {
      throw const FormatException('Map clear, caution and danger.');
    }

    final factor = config['metersPerUnit'] ?? 1;
    if (factor is! num || !factor.isFinite || factor <= 0) {
      throw const FormatException('metersPerUnit must be positive.');
    }
    final distanceField = config.containsKey('distanceField')
        ? requiredField('distanceField')
        : null;
    final invalidDistances = <num>{};
    if (config['invalidDistanceValues'] case final List<dynamic> configured) {
      for (final value in configured) {
        if (value is! num || !value.isFinite) {
          throw const FormatException('Invalid distance sentinel.');
        }
        invalidDistances.add(value);
      }
    } else if (config.containsKey('invalidDistanceValues')) {
      throw const FormatException('invalidDistanceValues must be a list.');
    }

    double? distanceLimit(String key) {
      if (!config.containsKey(key)) return null;
      final value = config[key];
      if (value is! num || !value.isFinite || value < 0) {
        throw const FormatException('Invalid distance range.');
      }
      return value.toDouble();
    }

    final minimum = distanceLimit('minimumDistanceMeters');
    final maximum = distanceLimit('maximumDistanceMeters');
    final hasDistanceRules =
        invalidDistances.isNotEmpty || minimum != null || maximum != null;
    if ((hasDistanceRules && distanceField == null) ||
        (minimum != null && maximum != null && minimum > maximum)) {
      throw const FormatException(
        'Distance rules require a field and an ordered range.',
      );
    }
    final faultValues = <String>{'fault'};
    if (config['faultHealthValues'] case final List<dynamic> configured) {
      for (final item in configured) {
        if (item is! String || item.trim().isEmpty || item.length > 120) {
          throw const FormatException('Invalid sensor fault value.');
        }
        faultValues.add(item.trim().toLowerCase());
      }
    } else if (config.containsKey('faultHealthValues')) {
      throw const FormatException('faultHealthValues must be a list.');
    }
    return GlassesBleProfile._(
      serviceUuid: service,
      characteristicUuid: characteristic,
      warningField: requiredField('warningField'),
      levels: Map.unmodifiable(levels),
      distanceField: distanceField,
      metersPerUnit: factor.toDouble(),
      invalidDistanceValues: Set.unmodifiable(invalidDistances),
      minimumDistanceMeters: minimum,
      maximumDistanceMeters: maximum,
      batteryField: config.containsKey('batteryField')
          ? requiredField('batteryField')
          : null,
      healthField: config.containsKey('healthField')
          ? requiredField('healthField')
          : null,
      sequenceField: config.containsKey('sequenceField')
          ? requiredField('sequenceField')
          : null,
      faultHealthValues: Set.unmodifiable(faultValues),
    );
  }

  GlassesTelemetryPacket parse(
    List<int> bytes,
    DateTime receivedAt, {
    required bool simulated,
  }) {
    return parseCurrent(
      bytes,
      receivedAt,
      simulated: simulated,
      acceptSequence: (_) => true,
    )!;
  }

  GlassesTelemetryPacket? parseCurrent(
    List<int> bytes,
    DateTime receivedAt, {
    required bool simulated,
    required bool Function(int) acceptSequence,
  }) {
    if (isEsp32Prototype) {
      final frame = Esp32GlassesFrame.decode(bytes);
      final distance = frame.distanceMm;
      final pitch = frame.pitchHundredths;
      return GlassesTelemetryPacket(
        ObstacleReading(
          level: frame.warning,
          distanceMeters: distance == null ? null : distance / 1000,
          receivedAt: receivedAt,
          isSimulated: simulated,
          sensorFault: frame.health == Esp32RangeHealth.fault,
        ),
        GlassesDeviceHealth(
          pitchDegrees: pitch == null ? null : (pitch / 100).round(),
          reportedStatus: switch (frame.health) {
            Esp32RangeHealth.starting => 'range sensor starting',
            Esp32RangeHealth.valid => 'range sensor active',
            Esp32RangeHealth.noReturn => 'no reliable range measurement',
            Esp32RangeHealth.fault => 'range sensor fault',
          },
        ),
        esp32Frame: frame,
      );
    }
    if (bytes.isEmpty || bytes.length > 4096) {
      throw const FormatException('Missing or oversized BLE telemetry.');
    }
    final payload = jsonDecode(utf8.decode(bytes));
    if (payload is! Map<String, dynamic>) {
      throw const FormatException('Expected a BLE telemetry object.');
    }
    final sequenceKey = sequenceField;
    if (sequenceKey != null) {
      final sequence = payload[sequenceKey];
      if (sequence is! int || sequence < 0 || sequence > 0x1fffffffffffff) {
        throw const FormatException('Invalid monotonic BLE sequence.');
      }
      if (!acceptSequence(sequence)) return null;
    }
    final rawWarning = payload[warningField];
    final level = rawWarning is String || rawWarning is num
        ? levels[rawWarning.toString()]
        : null;
    if (level == null) {
      throw const FormatException('Unrecognized obstacle warning level.');
    }

    final rawDistance = payload[distanceField];
    final scaled = rawDistance is num ? rawDistance * metersPerUnit : null;
    final minimum = minimumDistanceMeters;
    final maximum = maximumDistanceMeters;
    final strictDistance =
        invalidDistanceValues.isNotEmpty || minimum != null || maximum != null;
    final distance =
        scaled != null &&
            scaled.isFinite &&
            scaled >= 0 &&
            !invalidDistanceValues.contains(rawDistance) &&
            (minimum == null || scaled >= minimum) &&
            (maximum == null || scaled <= maximum)
        ? scaled
        : null;
    final rawBattery = payload[batteryField];
    final battery = rawBattery is int && rawBattery >= 0 && rawBattery <= 100
        ? rawBattery
        : null;
    final rawHealth = payload[healthField];
    final status =
        rawHealth is String &&
            rawHealth.trim().isNotEmpty &&
            rawHealth.length <= 120
        ? rawHealth.trim()
        : null;
    final healthFieldSupplied =
        healthField != null && payload.containsKey(healthField);
    final fault = faultHealthValues.contains(status?.toLowerCase());
    if (level == ObstacleWarningLevel.clear &&
        !fault &&
        (((rawDistance != null || strictDistance) && distance == null) ||
            (rawBattery != null && battery == null) ||
            (healthFieldSupplied && status == null))) {
      throw const FormatException(
        'Invalid fields for a no-warning sensor reading.',
      );
    }

    return GlassesTelemetryPacket(
      ObstacleReading(
        level: fault && level == ObstacleWarningLevel.clear ? null : level,
        distanceMeters: fault ? null : distance,
        receivedAt: receivedAt,
        isSimulated: simulated,
        sensorFault: fault,
      ),
      GlassesDeviceHealth(batteryPercent: battery, reportedStatus: status),
    );
  }
}
