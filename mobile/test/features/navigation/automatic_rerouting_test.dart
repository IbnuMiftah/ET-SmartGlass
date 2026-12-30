import 'dart:async';

import 'package:et_smartglass/features/navigation/services/walking_navigation_controller.dart';
import 'package:et_smartglass/features/navigation/services/walking_navigation_ports.dart';
import 'package:et_smartglass/features/voice/models/voice_utterance.dart';
import 'package:et_smartglass/features/voice/services/speech_engine.dart';
import 'package:et_smartglass/features/voice/services/voice_feedback_service.dart';
import 'package:flutter_test/flutter_test.dart';

final _start = GeoPoint(9.01, 38.74);
final _turn = GeoPoint(9.011, 38.74);
final _offRoute = GeoPoint(9.012, 38.739);
final _finish = GeoPoint(9.011, 38.743);
final _original = [
  WalkingStep('Walk north.', [_start, _turn]),
  WalkingStep('Walk east.', [_turn, _finish]),
];

class _Request {
  final GeoPoint origin;
  final GeoPoint destination;
  final WalkingRouteCancellation cancellation;
  final reply = Completer<List<WalkingStep>>();

  _Request(this.origin, this.destination, this.cancellation);
}

class _Fixture
    implements WalkingLocationSource, CancellablePedestrianRouteSource {
  var now = DateTime.utc(2026, 11, 20);
  final updates = StreamController<LocationFix>.broadcast(sync: true);
  final requests = <_Request>[];
  bool _disposedGuidance = false;
  final engine = FakeSpeechEngine();
  late final voice = VoiceFeedbackService(engine: engine);
  late final guidance = WalkingNavigationController(
    location: this,
    routes: this,
    voice: voice,
    clock: () => now,
  );

  Future<void> start({bool auto = true}) =>
      guidance.start(_finish, automaticRerouting: auto);

  @override
  Future<LocationFix> current() async => LocationFix(_start, 5, now);

  @override
  Stream<LocationFix> watch() => updates.stream;

  @override
  Future<List<WalkingStep>> route(GeoPoint origin, GeoPoint destination) =>
      throw StateError('Expected a cancellable request.');

  @override
  Future<List<WalkingStep>> routeWithCancellation(
    GeoPoint origin,
    GeoPoint destination,
    WalkingRouteCancellation cancellation,
  ) {
    final record = _Request(origin, destination, cancellation);
    requests.add(record);
    if (requests.length == 1) record.reply.complete(_original);
    return record.reply.future;
  }

  void fix(GeoPoint point, {int seconds = 3, double accuracy = 5}) {
    now = now.add(Duration(seconds: seconds));
    updates.add(LocationFix(point, accuracy, now));
  }

  Future<void> deviate() async {
    for (var index = 0; index < 3; index++) {
      fix(_offRoute);
    }
    await pumpEventQueue();
  }

  void disposeGuidance() {
    if (_disposedGuidance) return;
    _disposedGuidance = true;
    guidance.dispose();
  }

  Future<void> dispose() async {
    disposeGuidance();
    voice.dispose();
    await updates.close();
  }
}

void main() {
  late _Fixture fixture;

  setUp(() => fixture = _Fixture());
  tearDown(() => fixture.dispose());

  test(
    'requires trip consent and avoids a request on a later segment of the original path',
    () async {
      await fixture.start(auto: false);
      await fixture.deviate();
      expect(fixture.requests, hasLength(1));
      expect(fixture.guidance.status, WalkingStatus.paused);

      fixture.fix(GeoPoint(9.011, 38.7415));
      expect(fixture.guidance.instruction, 'Walk east.');
      expect(fixture.requests, hasLength(1));
    },
  );

  test(
    'uses sustained unique fixes, preserves safety speech, and installs one replacement',
    () async {
      await fixture.voice.enqueue(
        'BLE safety warning',
        priority: VoicePriority.safety,
      );
      await fixture.start();
      fixture.fix(_offRoute);
      fixture.fix(_offRoute, seconds: 0);
      fixture.updates.add(
        LocationFix(
          _offRoute,
          3,
          fixture.now.subtract(const Duration(seconds: 1)),
        ),
      );
      fixture.fix(_offRoute);
      await pumpEventQueue();
      expect(fixture.requests, hasLength(1));
      fixture.fix(_offRoute);
      await pumpEventQueue();
      expect(fixture.requests, hasLength(2));
      final request = fixture.requests.last;
      expect(request.origin, same(_offRoute));
      expect(request.destination, same(_finish));
      expect(fixture.guidance.status, WalkingStatus.recalculating);
      expect(fixture.guidance.instruction, isNull);
      expect(
        fixture.voice.pendingUtterances.single.text,
        'Recalculating the walking route.',
      );
      expect(fixture.engine.stopCount, 0);

      fixture.fix(_offRoute);
      fixture.fix(_offRoute);
      expect(fixture.requests, hasLength(2));
      expect(fixture.voice.pendingCount, 1);
      request.reply.complete([
        WalkingStep('Take the replacement path.', [_offRoute, _finish]),
      ]);
      await pumpEventQueue();
      expect(fixture.guidance.instruction, 'Take the replacement path.');
      expect(
        fixture.voice.pendingUtterances.single.text,
        'Take the replacement path.',
      );
      expect(fixture.voice.activeUtterance?.priority, VoicePriority.safety);
      expect(fixture.engine.stopCount, 0);
    },
  );

  test(
    'a return to the existing route cancels the replacement and ignores its late result',
    () async {
      await fixture.start();
      await fixture.deviate();
      final pending = fixture.requests.last;
      fixture.fix(GeoPoint(9.011, 38.7415));
      expect(pending.cancellation.isCancelled, isTrue);
      expect(fixture.guidance.instruction, 'Walk east.');
      pending.reply.complete([
        WalkingStep('Obsolete detour.', [_offRoute, _finish]),
      ]);
      await pumpEventQueue();
      expect(fixture.guidance.instruction, 'Walk east.');
      expect(
        fixture.engine.attemptedTexts,
        isNot(contains('Obsolete detour.')),
      );
    },
  );

  test(
    'imprecise or timed-out evidence invalidates an in-flight request',
    () async {
      await fixture.start();
      await fixture.deviate();
      final pending = fixture.requests.last;
      fixture.fix(_offRoute, accuracy: 75);
      expect(pending.cancellation.isCancelled, isTrue);
      pending.reply.complete([
        WalkingStep('Obsolete detour.', [_offRoute, _finish]),
      ]);
      await pumpEventQueue();
      expect(fixture.guidance.status, WalkingStatus.paused);
      expect(fixture.guidance.instruction, isNull);
      await fixture.deviate();
      expect(fixture.requests, hasLength(2));
      fixture.fix(_offRoute, seconds: 31);
      await fixture.deviate();
      expect(fixture.requests, hasLength(3));
      final stale = fixture.requests.last;
      fixture.now = fixture.now.add(const Duration(seconds: 13));
      stale.reply.complete([
        WalkingStep('Too late.', [_offRoute, _finish]),
      ]);
      await pumpEventQueue();
      expect(fixture.guidance.status, WalkingStatus.paused);
      expect(fixture.guidance.instruction, isNull);
    },
  );

  test(
    'rejects unrelated replacements and prevents retry storms on provider failure',
    () async {
      await fixture.start();
      await fixture.deviate();
      final wrong = fixture.requests.last;
      wrong.reply.complete([
        WalkingStep('Unrelated path.', [GeoPoint(0, 0), GeoPoint(0.01, 0)]),
      ]);
      await pumpEventQueue();
      expect(fixture.guidance.status, WalkingStatus.rerouteUnavailable);
      expect(fixture.guidance.instruction, isNull);
      await fixture.deviate();
      expect(fixture.requests, hasLength(2));
      fixture.fix(_offRoute, seconds: 31);
      await fixture.deviate();
      expect(fixture.requests, hasLength(3));
      fixture.requests.last.reply.completeError(Exception('offline'));
      await pumpEventQueue();
      expect(fixture.guidance.status, WalkingStatus.rerouteUnavailable);
    },
  );

  testWidgets(
    'silent GPS cancels a pending request before the provider replies',
    (tester) async {
      await fixture.start();
      for (var index = 0; index < 3; index++) {
        fixture.fix(_offRoute);
      }
      await tester.pump();
      final request = fixture.requests.last;
      expect(fixture.guidance.status, WalkingStatus.recalculating);
      fixture.now = fixture.now.add(const Duration(seconds: 12));
      await tester.pump(const Duration(seconds: 12));
      expect(request.cancellation.isCancelled, isTrue);
      expect(fixture.guidance.status, WalkingStatus.paused);
      expect(
        fixture.voice.activeUtterance?.text,
        isNot('Recalculating the walking route.'),
      );
      request.reply.complete([
        WalkingStep('Do not play.', [_offRoute, _finish]),
      ]);
      await tester.pump();
      expect(fixture.guidance.instruction, isNull);
      fixture.disposeGuidance();
    },
  );

  test(
    'rejects a replacement that ends short of the confirmed destination',
    () async {
      await fixture.start();
      await fixture.deviate();
      fixture.requests.last.reply.complete([
        WalkingStep('Ends before reaching the destination.', [
          _offRoute,
          GeoPoint(9.011, 38.7422),
        ]),
      ]);
      await pumpEventQueue();
      expect(fixture.guidance.status, WalkingStatus.rerouteUnavailable);
      expect(
        fixture.engine.attemptedTexts,
        isNot(contains('You are near the destination.')),
      );
    },
  );

  test(
    'stop cancels an outstanding reroute and leaves the session idle',
    () async {
      await fixture.start();
      await fixture.deviate();
      final pending = fixture.requests.last;
      fixture.guidance.stop();
      expect(pending.cancellation.isCancelled, isTrue);
      pending.reply.complete([
        WalkingStep('Do not play.', [_offRoute, _finish]),
      ]);
      await pumpEventQueue();
      expect(fixture.guidance.status, WalkingStatus.idle);
      expect(fixture.guidance.instruction, isNull);
      expect(fixture.engine.attemptedTexts, isNot(contains('Do not play.')));
    },
  );

  test(
    'disposal cancels a pending replacement and blocks all late speech',
    () async {
      await fixture.start();
      await fixture.deviate();
      final pending = fixture.requests.last;
      fixture.disposeGuidance();
      expect(pending.cancellation.isCancelled, isTrue);
      final before = fixture.engine.attemptedTexts;
      pending.reply.complete([
        WalkingStep('Late result.', [_offRoute, _finish]),
      ]);
      await pumpEventQueue();
      expect(fixture.engine.attemptedTexts, before);
      expect(fixture.voice.pendingCount, 0);
    },
  );

  test(
    'a restarted trip waits for cancellation and refreshes an origin that became stale',
    () async {
      await fixture.start();
      await fixture.deviate();
      final old = fixture.requests.last;
      final destination = GeoPoint(9.014, 38.74);
      final restarting = fixture.guidance.start(destination);
      await pumpEventQueue();
      expect(old.cancellation.isCancelled, isTrue);
      expect(fixture.requests, hasLength(2));

      fixture.now = fixture.now.add(const Duration(seconds: 13));
      old.reply.complete([
        WalkingStep('Late result.', [_offRoute, _finish]),
      ]);
      await restarting;
      expect(fixture.requests, hasLength(2));
      expect(fixture.guidance.status, WalkingStatus.paused);

      final fresh = fixture.guidance.start(destination);
      await pumpEventQueue();
      expect(fixture.requests.last.destination, same(destination));
      fixture.requests.last.reply.complete([
        WalkingStep('Walk toward the new destination.', [_start, destination]),
      ]);
      await fresh;
      expect(fixture.guidance.instruction, 'Walk toward the new destination.');
      expect(fixture.engine.attemptedTexts, isNot(contains('Late result.')));
    },
  );
}
