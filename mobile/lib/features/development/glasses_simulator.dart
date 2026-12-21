import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:et_smartglass/core/services/performance_metrics.dart';

import 'package:et_smartglass/features/bluetooth/services/glasses_ble_controller.dart';
import 'package:et_smartglass/features/bluetooth/services/glasses_ble_profile.dart';
import 'package:et_smartglass/features/bluetooth/services/glasses_ble_transport.dart';
import 'package:et_smartglass/features/bluetooth/services/obstacle_alert_controller.dart';
import 'package:et_smartglass/features/bluetooth/services/obstacle_alert_port.dart';
import 'package:et_smartglass/features/development/simulator_audio.dart';
import 'package:et_smartglass/features/navigation/services/walking_navigation_controller.dart';
import 'package:et_smartglass/features/navigation/services/walking_navigation_ports.dart';
import 'package:et_smartglass/models/obstacle_telemetry.dart';
import 'package:et_smartglass/features/camera/services/glasses_snapshot_client.dart';
import 'package:et_smartglass/features/voice/services/speech_engine.dart';
import 'package:et_smartglass/features/voice/services/voice_feedback_service.dart';

const _definition = '''
{"service":"ca5696d0-250d-4817-9f6f-b28a66146250",
"characteristic":"dcb302f1-97c0-4069-af45-b1db8139aaf3",
"warningField":"warning","distanceField":"distance","batteryField":"battery","healthField":"status",
"warningCodes":{"clear":"clear","caution":"caution","danger":"danger"}}
''';

/// Isolated development fixture using the production controllers and codecs.
class GlassesSimulator {
  final _transport = _SimulatedBle();
  final PerformanceMetrics metrics = PerformanceMetrics();
  final FakeSpeechEngine engine = FakeSpeechEngine();
  late final VoiceFeedbackService voice;
  late final SimulatorAudio? audio;
  final walkingFixture = SimulatorWalkingFixture();
  late final WalkingNavigationController walking;
  late final _FixtureReadings _telemetry;
  late final GlassesBleController ble;
  late final ObstacleAlertController alerts;
  late final GlassesSnapshotClient camera;
  int _frame = 0;
  bool _failNextStill = false;
  bool _disposed = false;

  GlassesSimulator({
    Duration retryDelay = const Duration(milliseconds: 400),
    VoiceFeedbackService? audibleVoice,
    bool Function()? liveGlassesIdle,
  }) {
    audio = audibleVoice == null
        ? null
        : SimulatorAudio(
            live: audibleVoice,
            visual: engine,
            liveGlassesIdle: liveGlassesIdle ?? () => false,
          );
    voice = VoiceFeedbackService(engine: audio ?? engine, metrics: metrics);
    walking = WalkingNavigationController(
      location: walkingFixture,
      routes: walkingFixture,
      voice: voice,
      metrics: metrics,
    );
    ble = GlassesBleController(
      transport: _transport,
      profile: GlassesBleProfile.fromJson(_definition),
      voice: voice,
      retryDelay: retryDelay,
      metrics: metrics,
    );
    _telemetry = _FixtureReadings(ble);
    alerts = ObstacleAlertController.withSharedVoice(
      telemetryPort: _telemetry,
      voiceService: voice,
    );
    camera = GlassesSnapshotClient(
      Uri.parse('http://127.0.0.1/fixture'),
      metrics: metrics,
      networkDownload: (_, _) async {
        if (_failNextStill) {
          _failNextStill = false;
          throw const GlassesSnapshotException(
            'Simulated camera response failure.',
          );
        }
        return _renderSample(_frame++);
      },
    );
  }

  Future<void> connect() async {
    _transport.available = true;
    if (ble.selected != null) {
      _transport.accept();
      return;
    }
    await ble.discover();
    if (_disposed) return;
    _transport.peers.add(_SimulatedBle.peer);
    await ble.connect(_SimulatedBle.peer);
  }

  Future<File> pressTempleButton() => camera.captureSnapshot();

  void failNextStill() => _failNextStill = true;

  void loseLink() {
    _transport.available = false;
    _transport.link?.add(GlassesBleLink.disconnected);
  }

  void sendLevel(String level, {double? distance, int? battery}) {
    _transport.packets?.add(
      utf8.encode(
        jsonEncode({
          'warning': level,
          'distance': ?distance,
          'battery': ?battery,
        }),
      ),
    );
  }

  void invalidReading() => _transport.packets?.add([0xff]);

  void sensorFault() => _transport.packets?.add(
    utf8.encode(
      '{"warning":"clear","distance":3,"battery":8,"status":"fault"}',
    ),
  );

  void delayedClear() => _telemetry.delayedClear();

  void duplicateReading() => _telemetry.duplicate();

  Future<void> audible(bool enabled) async {
    final adapter = audio;
    if (adapter == null || adapter.enabled == enabled) return;
    await voice.stop();
    if (!_disposed) adapter.enabled = enabled;
  }

  void finishSpeech() {
    final count = engine.trackedCallCount;
    if (count > 0) engine.completeCall(count - 1);
  }

  static Future<Uint8List> _renderSample(int frame) async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final paint = ui.Paint()..color = const ui.Color(0xff14243c);
    canvas.drawRect(const ui.Rect.fromLTWH(0, 0, 320, 200), paint);
    paint.color = const ui.Color(0xff59d4df);
    canvas.drawRect(ui.Rect.fromLTWH(30 + (frame % 5) * 50, 66, 48, 88), paint);
    paint.color = const ui.Color(0xffe7a749);
    canvas.drawCircle(const ui.Offset(268, 40), 20, paint);
    final picture = recorder.endRecording();
    final image = await picture.toImage(320, 200);
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      return data!.buffer.asUint8List();
    } finally {
      image.dispose();
      picture.dispose();
    }
  }

  void dispose() {
    _disposed = true;
    walking.dispose();
    walkingFixture.dispose();
    alerts.dispose();
    _telemetry.dispose();
    ble.dispose();
    voice.dispose();
    _transport.dispose();
    metrics.dispose();
  }
}

class _SimulatedBle implements GlassesBleTransport {
  static const peer = GlassesBlePeer('simulated-glasses', 'Simulated glasses');
  final peers = StreamController<GlassesBlePeer>.broadcast(sync: true);
  final _streams = <StreamController<Object?>>[];
  StreamController<GlassesBleLink>? link;
  StreamController<List<int>>? packets;
  bool available = true;
  bool _disposed = false;

  @override
  bool get isSimulated => true;

  @override
  Future<void> requestAccess() async {}

  @override
  Stream<GlassesBlePeer> scan() => peers.stream;

  @override
  Stream<GlassesBleLink> connect(GlassesBlePeer peer) {
    final connection = StreamController<GlassesBleLink>.broadcast(sync: true);
    _streams.add(connection);
    link = connection;
    scheduleMicrotask(() {
      if (_disposed || !identical(link, connection)) return;
      if (available) {
        accept();
      } else {
        connection.add(GlassesBleLink.disconnected);
      }
    });
    return connection.stream;
  }

  void accept() {
    if (!_disposed && available) link?.add(GlassesBleLink.connected);
  }

  @override
  Stream<List<int>> notifications(GlassesBlePeer peer) {
    final readings = StreamController<List<int>>.broadcast(sync: true);
    _streams.add(readings);
    packets = readings;
    return readings.stream;
  }

  void dispose() {
    _disposed = true;
    unawaited(peers.close());
    for (final stream in _streams) {
      unawaited(stream.close());
    }
  }
}

class _FixtureReadings implements ObstacleTelemetryPort {
  final GlassesBleController ble;
  final _readings = StreamController<ObstacleReading>.broadcast(sync: true);
  late final StreamSubscription<ObstacleReading> _subscription;
  ObstacleReading? _last;

  _FixtureReadings(this.ble) {
    _subscription = ble.obstacleReadingStream.listen((reading) {
      _last = reading;
      _readings.add(reading);
    });
  }

  @override
  bool get isSimulated => true;

  @override
  Stream<bool> get connectionStatusStream => ble.connectionStatusStream;

  @override
  Stream<ObstacleReading> get obstacleReadingStream => _readings.stream;

  void delayedClear() {
    final latest = _last;
    if (latest == null) return;
    _readings.add(
      ObstacleReading(
        distanceMeters: 3,
        level: ObstacleWarningLevel.clear,
        receivedAt: latest.receivedAt.subtract(
          const Duration(milliseconds: 500),
        ),
        isSimulated: true,
      ),
    );
  }

  void duplicate() {
    final latest = _last;
    if (latest != null) _readings.add(latest);
  }

  void dispose() {
    unawaited(_subscription.cancel());
    unawaited(_readings.close());
  }
}

class SimulatorWalkingFixture
    implements WalkingLocationSource, PedestrianRouteSource {
  static final origin = GeoPoint(9.010, 38.740);
  static final turn = GeoPoint(9.011, 38.740);
  static final destination = GeoPoint(9.011, 38.741);
  final _fixes = StreamController<LocationFix>.broadcast();
  bool routingAvailable = true;

  @override
  Future<LocationFix> current() async => LocationFix(origin, 5, DateTime.now());

  @override
  Stream<LocationFix> watch() => _fixes.stream;

  @override
  Future<List<WalkingStep>> route(GeoPoint origin, GeoPoint destination) async {
    if (!routingAvailable) {
      throw const WalkingLocationException(
        'Simulated routing network unavailable.',
      );
    }
    return [
      WalkingStep('Follow the simulated walkway north.', [origin, turn]),
      WalkingStep('Turn right on the simulated path.', [turn, destination]),
    ];
  }

  void emit({bool reliable = true, bool atTurn = false}) {
    _fixes.add(
      LocationFix(atTurn ? turn : origin, reliable ? 5 : 80, DateTime.now()),
    );
  }

  void dispose() => unawaited(_fixes.close());
}
