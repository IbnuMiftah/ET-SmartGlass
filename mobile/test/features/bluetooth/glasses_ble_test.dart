import 'dart:async';
import 'dart:convert';

import 'package:et_smartglass/features/bluetooth/services/glasses_ble_controller.dart';
import 'package:et_smartglass/features/bluetooth/services/glasses_ble_profile.dart';
import 'package:et_smartglass/features/bluetooth/services/glasses_ble_transport.dart';
import 'package:et_smartglass/features/bluetooth/services/obstacle_alert_controller.dart';
import 'package:et_smartglass/models/obstacle_telemetry.dart';
import 'package:et_smartglass/features/voice/models/voice_utterance.dart';
import 'package:et_smartglass/features/voice/services/speech_engine.dart';
import 'package:et_smartglass/features/voice/services/voice_feedback_service.dart';
import 'package:flutter_test/flutter_test.dart';

const _profileJson = '''
{
  "service": "ca5696d0-250d-4817-9f6f-b28a66146250",
  "characteristic": "dcb302f1-97c0-4069-af45-b1db8139aaf3",
  "warningField": "proximity",
  "warningCodes": {"ok": "clear", "near": "caution", "close": "danger"},
  "distanceField": "cm",
  "metersPerUnit": 0.01,
  "batteryField": "battery",
  "healthField": "status"
}
''';

class _BleTransport implements GlassesBleTransport {
  final peers = StreamController<GlassesBlePeer>.broadcast(sync: true);
  final links = <StreamController<GlassesBleLink>>[];
  final packets = <StreamController<List<int>>>[];
  int subscriptions = 0;
  int disconnects = 0;
  bool permission = true;
  @override
  final bool isSimulated;

  _BleTransport({this.isSimulated = true});

  @override
  Future<void> requestAccess() async {
    if (!permission) {
      throw const GlassesBleException('Bluetooth permission denied.');
    }
  }

  @override
  Stream<GlassesBlePeer> scan() => peers.stream;

  @override
  Stream<GlassesBleLink> connect(GlassesBlePeer peer) {
    final link = StreamController<GlassesBleLink>.broadcast(
      sync: true,
      onCancel: () => disconnects++,
    );
    links.add(link);
    return link.stream;
  }

  @override
  Stream<List<int>> notifications(GlassesBlePeer peer) {
    subscriptions++;
    final stream = StreamController<List<int>>.broadcast(sync: true);
    packets.add(stream);
    return stream.stream;
  }

  Future<void> close() async {
    await peers.close();
    for (final controller in links) {
      await controller.close();
    }
    for (final controller in packets) {
      await controller.close();
    }
  }
}

void main() {
  final profile = GlassesBleProfile.fromJson(_profileJson);
  final epoch = DateTime.utc(2026, 11, 20);

  test(
    'configurable payload maps the controller warning and validates optional fields',
    () {
      final packet = profile.parse(
        utf8.encode(
          '{"proximity":"near","cm":140,"battery":42,"status":"normal"}',
        ),
        epoch,
        simulated: true,
      );
      expect(packet.reading.level, ObstacleWarningLevel.caution);
      expect(packet.reading.distanceMeters, closeTo(1.4, 0.0001));
      expect(packet.reading.receivedAt, epoch);
      expect(packet.reading.isSimulated, isTrue);
      expect(packet.health.batteryPercent, 42);
      expect(packet.health.reportedStatus, 'normal');
      expect(
        profile
            .parse(utf8.encode('{"proximity":"ok"}'), epoch, simulated: false)
            .reading
            .isValid,
        isTrue,
      );

      for (final payload in [
        '{"proximity":"unknown"}',
        '{"proximity":"ok","cm":-1}',
        '{"proximity":"ok","battery":101}',
        '{"proximity":"ok","status":false}',
        'not JSON',
      ]) {
        expect(
          () => profile.parse(utf8.encode(payload), epoch, simulated: true),
          throwsFormatException,
        );
      }
    },
  );

  test(
    'deduplicates discovery, reconnects once, and waits for fresh telemetry',
    () async {
      final transport = _BleTransport();
      final ble = GlassesBleController(
        transport: transport,
        profile: profile,
        retryDelay: Duration.zero,
        clock: () => epoch,
      );
      final alerts = ObstacleAlertController(
        telemetryPort: ble,
        clock: () => epoch,
      );
      const glasses = GlassesBlePeer('fixture', 'Test glasses');
      try {
        transport.permission = false;
        await ble.discover();
        expect(ble.phase, GlassesBlePhase.failed);
        transport.permission = true;
        await ble.discover();
        transport.peers.add(glasses);
        transport.peers.add(glasses);
        expect(ble.peers, hasLength(1));

        await ble.connect(ble.peers.single);
        final link = transport.links.single;
        link.add(GlassesBleLink.connected);
        link.add(GlassesBleLink.connected);
        expect(transport.subscriptions, 1);
        transport.packets.single.add(
          utf8.encode('{"proximity":"close","cm":38,"battery":42}'),
        );
        await pumpEventQueue();
        expect(alerts.state.status, ObstacleAlertStatus.danger);
        expect(ble.health?.batteryPercent, 42);

        link.add(GlassesBleLink.disconnected);
        expect(ble.phase, GlassesBlePhase.retrying);
        await pumpEventQueue();
        expect(alerts.state.status, ObstacleAlertStatus.disconnected);
        expect(transport.links, hasLength(2));
        expect(transport.disconnects, 1);

        transport.links.last.add(GlassesBleLink.connected);
        transport.packets.first.add(utf8.encode('{"proximity":"ok"}'));
        await pumpEventQueue();
        expect(
          alerts.state.unknownReason,
          ObstacleUnknownReason.awaitingReading,
        );
        expect(transport.subscriptions, 2);
        expect(ble.health, isNull);
        transport.packets.last.add(utf8.encode('{"proximity":"near"}'));
        await pumpEventQueue();
        expect(alerts.state.status, ObstacleAlertStatus.caution);

        transport.packets.last.add([0xff]);
        await pumpEventQueue();
        expect(
          alerts.state.unknownReason,
          ObstacleUnknownReason.invalidReading,
        );
        transport.links.last.add(GlassesBleLink.disconnected);
        await ble.disconnect();
        await pumpEventQueue();
        expect(transport.links, hasLength(2));
        expect(ble.phase, GlassesBlePhase.idle);
      } finally {
        alerts.dispose();
        ble.dispose();
        await pumpEventQueue();
        await transport.close();
      }
    },
  );

  test(
    'removes an unsaid connection notice on loss and queues the disconnect warning',
    () async {
      final engine = FakeSpeechEngine();
      final voice = VoiceFeedbackService(engine: engine);
      final transport = _BleTransport(isSimulated: false);
      final ble = GlassesBleController(
        transport: transport,
        profile: profile,
        voice: voice,
      );
      final alerts = ObstacleAlertController.withSharedVoice(
        telemetryPort: ble,
        voiceService: voice,
      );
      try {
        await voice.enqueue('Hold speech', priority: VoicePriority.safety);
        await ble.discover();
        transport.peers.add(const GlassesBlePeer('fixture', 'Test glasses'));
        await ble.connect(ble.peers.single);
        transport.links.single.add(GlassesBleLink.connected);
        expect(voice.pendingUtterances.single.text, 'Glasses connected.');
        expect(voice.pendingUtterances.single.priority, VoicePriority.scene);

        transport.links.single.add(GlassesBleLink.disconnected);
        await pumpEventQueue();
        expect(voice.pendingUtterances.single.priority, VoicePriority.safety);
        expect(
          voice.pendingUtterances.single.text,
          startsWith('Glasses disconnected.'),
        );
        await ble.disconnect();
      } finally {
        alerts.dispose();
        ble.dispose();
        voice.dispose();
        await pumpEventQueue();
        await transport.close();
      }
    },
  );

  test(
    'contextual live reconnect cues distinguish a BLE link from verified telemetry',
    () async {
      final engine = FakeSpeechEngine();
      final voice = VoiceFeedbackService(
        engine: engine,
        cueContext: () => true,
      );
      final transport = _BleTransport(isSimulated: false);
      final ble = GlassesBleController(
        transport: transport,
        profile: profile,
        voice: voice,
        retryDelay: Duration.zero,
      );
      final alerts = ObstacleAlertController.withSharedVoice(
        telemetryPort: ble,
        voiceService: voice,
      );
      try {
        await ble.discover();
        transport.peers.add(const GlassesBlePeer('fixture', 'Glasses fixture'));
        await ble.connect(ble.peers.single);
        transport.links.first.add(GlassesBleLink.connected);
        expect(
          engine.activeText,
          'Glasses connected. Open Device Status for sensor updates.',
        );
        transport.links.first.add(GlassesBleLink.disconnected);
        await pumpEventQueue();
        expect(engine.activeText, startsWith('Glasses disconnected.'));
        expect(engine.stopCount, 1);
        transport.links.last.add(GlassesBleLink.connected);
        await pumpEventQueue();
        expect(
          alerts.state.unknownReason,
          ObstacleUnknownReason.awaitingReading,
        );
        expect(
          engine.activeText,
          'Glasses reconnected. Open Device Status for sensor updates.',
        );
      } finally {
        alerts.dispose();
        ble.dispose();
        voice.dispose();
        await pumpEventQueue();
        await transport.close();
      }
    },
  );

  test(
    'a fault gates clear and preserves real warnings with bad companion values',
    () async {
      final transport = _BleTransport();
      final configured = GlassesBleProfile.fromJson(
        _profileJson.replaceAll('"cm"', '"mm"').replaceFirst('0.01', '0.001'),
      );
      final engine = FakeSpeechEngine();
      final voice = VoiceFeedbackService(engine: engine);
      final ble = GlassesBleController(
        transport: transport,
        profile: configured,
        voice: voice,
      );
      final alerts = ObstacleAlertController.withSharedVoice(
        telemetryPort: ble,
        voiceService: voice,
      );
      try {
        await ble.discover();
        transport.peers.add(const GlassesBlePeer('fixture', 'Test glasses'));
        await ble.connect(ble.peers.single);
        transport.links.single.add(GlassesBleLink.connected);
        final notifications = transport.packets.single;

        notifications.add(
          utf8.encode('{"proximity":"ok","mm":8190,"status":"fault"}'),
        );
        await pumpEventQueue();
        expect(alerts.state.unknownReason, ObstacleUnknownReason.sensorFault);
        expect(alerts.state.latestValidReading, isNull);
        expect(ble.health?.reportedStatus, 'fault');
        expect(engine.activeText, startsWith('The sensor reported a fault.'));

        notifications.add(
          utf8.encode(
            '{"proximity":"close","mm":-1,"battery":200,"status":"fault"}',
          ),
        );
        await pumpEventQueue();
        expect(alerts.state.status, ObstacleAlertStatus.danger);
        expect(alerts.state.latestValidReading?.distanceMeters, isNull);
        expect(ble.health?.batteryPercent, isNull);
        expect(engine.activeText, startsWith('Danger'));

        notifications.add(
          utf8.encode('{"proximity":"ok","mm":8190,"status":"fault"}'),
        );
        await pumpEventQueue();
        expect(alerts.state.unknownReason, ObstacleUnknownReason.sensorFault);
        expect(engine.activeText, startsWith('The sensor reported a fault.'));
        expect(engine.stopCount, 2);

        await voice.enqueue(
          'Unrelated real warning',
          priority: VoicePriority.safety,
        );
        notifications.add(
          utf8.encode('{"proximity":"ok","mm":3000,"status":"normal"}'),
        );
        await pumpEventQueue();
        expect(alerts.state.status, ObstacleAlertStatus.clear);
        expect(engine.activeText, 'Unrelated real warning');
        expect(
          engine.attemptedTexts.where(
            (text) => text.contains('No proximity warning.'),
          ),
          isEmpty,
        );
        expect(engine.stopCount, 3);

        final custom = GlassesBleProfile.fromJson(
          _profileJson.replaceFirst(
            '"healthField": "status"',
            '"healthField": "status", "faultHealthValues": ["hardware_not_ready"]',
          ),
        );
        expect(
          custom
              .parse(
                utf8.encode(
                  '{"proximity":"ok","status":" HARDWARE_NOT_READY "}',
                ),
                epoch,
                simulated: true,
              )
              .reading
              .isValid,
          isFalse,
        );
      } finally {
        alerts.dispose();
        ble.dispose();
        voice.dispose();
        await pumpEventQueue();
        await transport.close();
      }
    },
  );

  test(
    'configured raw sentinels and missing strict distances cannot appear clear',
    () {
      final configured = GlassesBleProfile.fromJson(
        _profileJson
            .replaceFirst(
              '"distanceField": "cm"',
              '"distanceField": "mm", "invalidDistanceValues": [0, 8190], "maximumDistanceMeters": 4',
            )
            .replaceFirst('0.01', '0.001'),
      );
      for (final payload in [
        '{"proximity":"ok","mm":null}',
        '{"proximity":"ok"}',
        '{"proximity":"ok","mm":8190}',
        '{"proximity":"ok","mm":0}',
        '{"proximity":"ok","mm":4500}',
      ]) {
        expect(
          () => configured.parse(utf8.encode(payload), epoch, simulated: true),
          throwsFormatException,
        );
      }
      final danger = configured.parse(
        utf8.encode('{"proximity":"close","mm":8190}'),
        epoch,
        simulated: true,
      );
      expect(danger.reading.level, ObstacleWarningLevel.danger);
      expect(danger.reading.distanceMeters, isNull);
      expect(
        configured
            .parse(
              utf8.encode('{"proximity":"ok","mm":3000}'),
              epoch,
              simulated: true,
            )
            .reading
            .distanceMeters,
        3,
      );
      expect(
        profile
            .parse(utf8.encode('{"proximity":"ok"}'), epoch, simulated: true)
            .reading
            .isValid,
        isTrue,
      );
    },
  );

  test('only an established session uses the spoken reconnect cue', () async {
    final engine = FakeSpeechEngine();
    final voice = VoiceFeedbackService(engine: engine);
    final transport = _BleTransport(isSimulated: false);
    final ble = GlassesBleController(
      transport: transport,
      profile: profile,
      voice: voice,
      retryDelay: Duration.zero,
    );
    try {
      await ble.discover();
      transport.peers.add(const GlassesBlePeer('fixture', 'Test glasses'));
      await ble.connect(ble.peers.single);
      transport.links.single.add(GlassesBleLink.disconnected);
      await pumpEventQueue();
      transport.links.last.add(GlassesBleLink.connected);
      expect(engine.activeText, 'Glasses connected.');
    } finally {
      ble.dispose();
      voice.dispose();
      await pumpEventQueue();
      await transport.close();
    }
  });

  test(
    'optional sequences ignore duplicates and replayed clear until the next link',
    () async {
      final transport = _BleTransport();
      final configured = GlassesBleProfile.fromJson(
        _profileJson.replaceFirst(
          '"healthField": "status"',
          '"healthField": "status", "sequenceField": "readingNumber"',
        ),
      );
      var now = epoch;
      final ble = GlassesBleController(
        transport: transport,
        profile: configured,
        retryDelay: Duration.zero,
        clock: () => now,
      );
      final alerts = ObstacleAlertController(
        telemetryPort: ble,
        clock: () => now,
      );
      try {
        await ble.discover();
        transport.peers.add(const GlassesBlePeer('fixture', 'Test glasses'));
        await ble.connect(ble.peers.single);
        transport.links.single.add(GlassesBleLink.connected);
        transport.packets.single.add(
          utf8.encode('{"proximity":"close","battery":30,"readingNumber":5}'),
        );
        await pumpEventQueue();
        final accepted = alerts.state.latestValidReading;
        now = now.add(const Duration(seconds: 1));
        transport.packets.single.add(
          utf8.encode('{"proximity":"ok","battery":95,"readingNumber":5}'),
        );
        transport.packets.single.add(
          utf8.encode('{"proximity":"ok","battery":90,"readingNumber":3}'),
        );
        await pumpEventQueue();
        expect(alerts.state.status, ObstacleAlertStatus.danger);
        expect(alerts.state.latestValidReading, same(accepted));
        expect(ble.health?.batteryPercent, 30);

        transport.links.first.add(GlassesBleLink.disconnected);
        await pumpEventQueue();
        transport.links.last.add(GlassesBleLink.connected);
        expect(alerts.state.latestValidReading, isNull);
        transport.packets.last.add(
          utf8.encode('{"proximity":"ok","readingNumber":1}'),
        );
        await pumpEventQueue();
        expect(alerts.state.status, ObstacleAlertStatus.clear);
      } finally {
        alerts.dispose();
        ble.dispose();
        await pumpEventQueue();
        await transport.close();
      }
    },
  );

  test('bounds repeated failed notification subscriptions', () async {
    final transport = _BleTransport();
    final ble = GlassesBleController(
      transport: transport,
      profile: profile,
      retryDelay: Duration.zero,
      maxRetries: 1,
    );
    try {
      await ble.discover();
      transport.peers.add(const GlassesBlePeer('fixture', 'Test glasses'));
      await ble.connect(ble.peers.single);
      transport.links.last.add(GlassesBleLink.connected);
      unawaited(transport.packets.last.close());
      await pumpEventQueue();
      expect(transport.links, hasLength(2));

      transport.links.last.add(GlassesBleLink.connected);
      unawaited(transport.packets.last.close());
      await pumpEventQueue();
      expect(transport.links, hasLength(2));
      expect(ble.phase, GlassesBlePhase.failed);
    } finally {
      ble.dispose();
      await pumpEventQueue();
      await transport.close();
    }
  });
}
