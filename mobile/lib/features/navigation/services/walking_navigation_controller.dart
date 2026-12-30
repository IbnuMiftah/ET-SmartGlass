import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:et_smartglass/core/services/performance_metrics.dart';
import 'package:et_smartglass/features/navigation/services/walking_navigation_ports.dart';
import 'package:et_smartglass/features/voice/models/voice_utterance.dart';
import 'package:et_smartglass/features/voice/services/voice_feedback_service.dart';

enum WalkingStatus {
  idle,
  acquiring,
  routing,
  guiding,
  paused,
  noRoute,
  recalculating,
  rerouteUnavailable,
  arrived,
}

class WalkingNavigationController extends ChangeNotifier {
  static const _voiceSource = 'pedestrian-navigation';
  static const _maxAccuracyMeters = 25.0;
  static const _offRouteMeters = 45.0;
  static const _endWithinMeters = 14.0;
  static const _rejoinWithinMeters = 25.0;
  static const _routeOriginToleranceMeters = _offRouteMeters;
  static const _routeDestinationToleranceMeters = _arrivalWithinMeters;
  static const _arrivalWithinMeters = 25.0;
  static const _deviationDuration = Duration(seconds: 6);
  static const _maxDeviationGap = Duration(seconds: 5);
  static const _minDeviatingFixes = 3;
  static const _rerouteCooldown = Duration(seconds: 30);
  static const _offRouteMessage =
      'You may be off the walking route. Return to it or request a new route.';

  final WalkingLocationSource location;
  final PedestrianRouteSource routes;
  final VoiceFeedbackService? voice;
  final PerformanceMetrics? metrics;
  final Duration staleAfter;
  final DateTime Function() _clock;

  WalkingStatus status = WalkingStatus.idle;
  String message = 'Enter the destination coordinates.';
  StreamSubscription<LocationFix>? _fixes;
  Timer? _staleTimer;
  Timer? _pendingCueTimer;
  bool _foreground = true;
  List<WalkingStep> _steps = const [];
  int _step = 0;
  int _generation = 0;
  DateTime? _observedAt;
  LocationFix? _latestFix;
  GeoPoint? _destination;
  bool _allowRerouting = false;
  DateTime? _deviationStart;
  DateTime? _deviationEnd;
  int _deviatingFixes = 0;
  DateTime? _lastReroute;
  WalkingRouteCancellation? _initialRequest;
  WalkingRouteCancellation? _reroute;
  Future<void>? _rerouteInFlight;
  int? _lastFixEvent;
  bool _disposed = false;

  WalkingNavigationController({
    required this.location,
    required this.routes,
    this.voice,
    this.metrics,
    this.staleAfter = const Duration(seconds: 12),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  String? get instruction =>
      status == WalkingStatus.guiding && _steps.isNotEmpty
      ? _steps[_step].instruction
      : null;

  void setForeground(bool foreground) {
    if (_disposed || _foreground == foreground) return;
    _foreground = foreground;
    if (foreground ||
        status == WalkingStatus.idle ||
        status == WalkingStatus.acquiring) {
      return;
    }
    if (status == WalkingStatus.arrived) {
      _cancelCue();
      return;
    }
    _clear();
    _set(
      WalkingStatus.paused,
      'Walking guidance paused outside the app. Confirm a destination to restart.',
    );
  }

  Future<void> start(
    GeoPoint destination, {
    bool automaticRerouting = false,
  }) async {
    if (_disposed || !_foreground) return;
    _clear();
    _destination = destination;
    _allowRerouting = automaticRerouting;
    final generation = _generation;
    _set(WalkingStatus.acquiring, 'Getting a precise location…');
    LocationFix origin;
    try {
      origin = await location.current();
    } on Exception catch (error) {
      if (generation == _generation) {
        _set(
          WalkingStatus.paused,
          error is WalkingLocationException
              ? error.message
              : 'Phone location is unavailable.',
        );
      }
      return;
    }
    if (generation != _generation) return;
    if (!_foreground) {
      _clear();
      _set(
        WalkingStatus.paused,
        'Confirm a destination with the app in the foreground.',
      );
      return;
    }
    _measureFix(origin);
    if (!_usable(origin)) {
      _set(
        WalkingStatus.paused,
        'The location is stale or imprecise. Try again outdoors.',
      );
      return;
    }

    final request = WalkingRouteCancellation();
    _initialRequest = request;
    _set(WalkingStatus.routing, 'Requesting a walking route…');
    if (generation != _generation) return;
    List<WalkingStep> steps;
    try {
      await _rerouteInFlight;
      if (generation != _generation) return;
      if (!_usable(origin)) {
        _locationPaused('The location became stale. Start guidance again.');
        return;
      }
      steps = await _route(origin.point, destination, request);
    } on Exception {
      if (generation == _generation) {
        _set(
          WalkingStatus.noRoute,
          'The walking route is unavailable. Check the connection and destination.',
        );
      }
      return;
    } on ArgumentError {
      if (generation == _generation) {
        _set(
          WalkingStatus.noRoute,
          'The routing service returned invalid geometry.',
        );
      }
      return;
    } finally {
      if (identical(_initialRequest, request)) _initialRequest = null;
    }
    if (generation != _generation) return;
    if (steps.isEmpty) {
      _set(
        WalkingStatus.noRoute,
        'No walking route was returned for this destination.',
      );
      return;
    }

    if (!_matchesTrip(steps, origin.point, destination)) {
      _set(
        WalkingStatus.noRoute,
        'The mapped walking route does not reach the confirmed points. Try a nearby entrance or path.',
      );
      return;
    }

    _steps = steps;
    _update(origin, countDeviation: false);
    _lastFixEvent = null;
    try {
      final fixes = location.watch().listen(
        (fix) {
          if (generation == _generation) {
            _measureFix(fix);
            _update(fix);
          }
        },
        onError: (Object _) {
          if (generation == _generation) {
            _locationPaused('GPS updates are unavailable.');
          }
        },
        onDone: () {
          if (generation == _generation) {
            _locationPaused('GPS updates ended. Start guidance again.');
          }
        },
      );
      if (generation == _generation) {
        _fixes = fixes;
      } else {
        unawaited(fixes.cancel());
      }
    } on Exception {
      if (generation == _generation) {
        _locationPaused('GPS updates could not start.');
      }
    }
  }

  void _measureFix(LocationFix fix) {
    final diagnostics = metrics;
    if (diagnostics == null) return;
    diagnostics.record(
      PerformanceMetric.gpsAccuracy,
      fix.accuracyMeters,
      successful: _usable(fix),
    );
    diagnostics.finish(PerformanceMetric.gpsFixInterval, _lastFixEvent);
    _lastFixEvent = diagnostics.mark();
  }

  bool _usable(LocationFix fix) {
    final age = _clock().difference(fix.recordedAt);
    return !age.isNegative &&
        age < staleAfter &&
        fix.accuracyMeters.isFinite &&
        fix.accuracyMeters > 0 &&
        fix.accuracyMeters <= _maxAccuracyMeters;
  }

  void _update(LocationFix fix, {bool countDeviation = true}) {
    final observedAt = _observedAt;
    if (observedAt != null && !fix.recordedAt.isAfter(observedAt)) return;
    if (!fix.recordedAt.isAfter(_clock())) _observedAt = fix.recordedAt;
    if (!_usable(fix)) {
      _locationPaused(
        'Location accuracy is too low or the fix is old. Guidance paused.',
      );
      return;
    }
    _latestFix = fix;
    _staleTimer?.cancel();
    _staleTimer = Timer(
      staleAfter - _clock().difference(fix.recordedAt),
      () => _locationPaused('GPS updates stopped. Guidance paused.'),
    );
    _follow(fix, countDeviation: countDeviation);
  }

  void _follow(LocationFix fix, {required bool countDeviation}) {
    var advanced = false;
    if (_steps[_step].distanceFrom(fix.point) > _offRouteMeters) {
      // Someone can miss a cue and still be walking along a later segment.
      final index = _nearRemainingStep(
        fix.point,
        _step + 1,
        _rejoinWithinMeters,
      );
      if (index == null) {
        if (_nearRemainingStep(fix.point, _step + 1, _offRouteMeters) != null) {
          _cancelReroute();
          _pause('Stay near the walking route until the position is clear.');
        } else {
          _handleDeviation(fix, count: countDeviation);
        }
        return;
      }
      _step = index;
      advanced = true;
    }
    _cancelReroute();

    final current = _steps[_step];
    if (current.end.distanceTo(fix.point) <= _endWithinMeters) {
      if (_step == _steps.length - 1) {
        _checkArrival(fix);
        return;
      }
      _step++;
      advanced = true;
    }
    if (advanced || status != WalkingStatus.guiding) {
      final instruction = _steps[_step].instruction;
      final generation = _generation;
      _cancelCue();
      if (_generation != generation) return;
      _set(WalkingStatus.guiding, 'Walking guidance active.');
      if (_generation == generation && status == WalkingStatus.guiding) {
        _announce(instruction);
      }
    }
  }

  void _checkArrival(LocationFix fix) {
    final distance = _destination!.distanceTo(fix.point);
    if (distance + fix.accuracyMeters > _arrivalWithinMeters) {
      _pause(
        distance <= _arrivalWithinMeters
            ? 'Waiting for a more precise location near the destination.'
            : 'The mapped path ends here. Check the confirmed destination.',
      );
      return;
    }
    _clear();
    _set(WalkingStatus.arrived, 'You are near the destination.');
    if (status == WalkingStatus.arrived) {
      _announce('You are near the destination.');
    }
  }

  int? _nearRemainingStep(GeoPoint point, int start, double range) {
    for (var index = start; index < _steps.length; index++) {
      if (_steps[index].distanceFrom(point) <= range) return index;
    }
    return null;
  }

  void _handleDeviation(LocationFix fix, {required bool count}) {
    if (_reroute != null) return;
    final generation = _generation;
    if (status != WalkingStatus.rerouteUnavailable) _pause(_offRouteMessage);
    final destination = _destination;
    if (!count ||
        !_allowRerouting ||
        destination == null ||
        _rerouteInFlight != null ||
        generation != _generation) {
      return;
    }
    final previous = _deviationEnd;
    if (previous != null &&
        fix.recordedAt.difference(previous) > _maxDeviationGap) {
      _clearDeviation();
    }
    _deviationStart ??= fix.recordedAt;
    _deviationEnd = fix.recordedAt;
    _deviatingFixes++;
    final lastTry = _lastReroute;
    final now = _clock();
    if (_deviatingFixes < _minDeviatingFixes ||
        fix.recordedAt.difference(_deviationStart!) < _deviationDuration ||
        (lastTry != null && now.difference(lastTry) < _rerouteCooldown)) {
      return;
    }

    _clearDeviation();
    _lastReroute = now;
    final request = WalkingRouteCancellation();
    _reroute = request;
    // Install the shared in-flight marker before any listener can act.
    final task = Future<void>.microtask(
      () => _recalculate(fix, destination, request),
    );
    _rerouteInFlight = task;
    unawaited(
      task.whenComplete(() {
        if (identical(_rerouteInFlight, task)) _rerouteInFlight = null;
      }),
    );
    _cancelCue();
    if (!identical(_reroute, request)) return;
    _set(WalkingStatus.recalculating, 'Recalculating the walking route…');
    if (identical(_reroute, request)) {
      _announce('Recalculating the walking route.');
    }
  }

  Future<void> _recalculate(
    LocationFix origin,
    GeoPoint destination,
    WalkingRouteCancellation request,
  ) async {
    if (!identical(_reroute, request) || request.isCancelled) return;
    try {
      final steps = await _route(origin.point, destination, request);
      if (!identical(_reroute, request)) return;
      final latest = _latestFix;
      if (latest == null || !_usable(latest)) {
        _locationPaused('GPS updates stopped. Guidance paused.');
        return;
      }
      if (!_matchesTrip(steps, origin.point, destination) ||
          !steps.any(
            (step) => step.distanceFrom(latest.point) <= _rejoinWithinMeters,
          )) {
        throw const FormatException(
          'Replacement route does not match the trip.',
        );
      }
      _reroute = null;
      _steps = steps;
      _step = _nearRemainingStep(latest.point, 0, _rejoinWithinMeters)!;
      _follow(latest, countDeviation: false);
    } on Exception {
      _rerouteFailed(request);
    } on ArgumentError {
      _rerouteFailed(request);
    }
  }

  void _rerouteFailed(WalkingRouteCancellation request) {
    if (!identical(_reroute, request)) return;
    _reroute = null;
    final generation = _generation;
    _cancelCue();
    if (generation != _generation) return;
    _set(
      WalkingStatus.rerouteUnavailable,
      'A new walking route is unavailable. Return to the previous route or try again.',
    );
    if (generation == _generation &&
        status == WalkingStatus.rerouteUnavailable) {
      _announce('A new walking route is unavailable.');
    }
  }

  bool _matchesTrip(
    List<WalkingStep> steps,
    GeoPoint origin,
    GeoPoint destination,
  ) =>
      steps.isNotEmpty &&
      steps.first.geometry.first.distanceTo(origin) <=
          _routeOriginToleranceMeters &&
      steps.last.end.distanceTo(destination) <=
          _routeDestinationToleranceMeters;

  Future<List<WalkingStep>> _route(
    GeoPoint origin,
    GeoPoint destination,
    WalkingRouteCancellation cancellation,
  ) {
    final provider = routes;
    return provider is CancellablePedestrianRouteSource
        ? provider.routeWithCancellation(origin, destination, cancellation)
        : provider.route(origin, destination);
  }

  void _clearDeviation() {
    _deviationStart = null;
    _deviationEnd = null;
    _deviatingFixes = 0;
  }

  void _cancelReroute() {
    _reroute?.cancel();
    _reroute = null;
    _clearDeviation();
  }

  void _locationPaused(String message) {
    _staleTimer?.cancel();
    _latestFix = null;
    _cancelReroute();
    _pause(message);
  }

  void _announce(String instruction) {
    final service = voice;
    if (service == null) return;
    _pendingCueTimer?.cancel();
    final generation = _generation;
    _pendingCueTimer = Timer(staleAfter, () {
      if (_generation == generation) {
        service.cancelPendingBySource(
          _voiceSource,
          priority: VoicePriority.navigation,
        );
      }
    });
    unawaited(
      service.enqueue(
        instruction,
        priority: VoicePriority.navigation,
        sourceKey: _voiceSource,
      ),
    );
  }

  void _cancelCue() {
    _pendingCueTimer?.cancel();
    _pendingCueTimer = null;
    unawaited(
      voice?.cancelBySource(_voiceSource, priority: VoicePriority.navigation),
    );
  }

  void _pause(String reason) {
    final generation = _generation;
    final hadGuidance =
        status == WalkingStatus.guiding ||
        status == WalkingStatus.recalculating;
    if (status == WalkingStatus.paused && message == reason) return;
    final changingStatus = status != WalkingStatus.paused;
    if (changingStatus) _cancelCue();
    if (generation != _generation) return;
    _set(WalkingStatus.paused, reason);
    if (hadGuidance &&
        generation == _generation &&
        status == WalkingStatus.paused) {
      _announce('Walking guidance paused. Check your position.');
    }
  }

  void repeatDirection() {
    final cue = instruction;
    final fix = _latestFix;
    if (cue != null && fix != null && _usable(fix)) _announce(cue);
  }

  void stop() {
    if (_disposed) return;
    _clear();
    _set(WalkingStatus.idle, 'Enter the destination coordinates.');
  }

  void _set(WalkingStatus next, String text) {
    status = next;
    message = text;
    notifyListeners();
  }

  void _clear() {
    _generation++;
    unawaited(_fixes?.cancel());
    _fixes = null;
    _staleTimer?.cancel();
    _staleTimer = null;
    _steps = const [];
    _step = 0;
    _observedAt = null;
    _latestFix = null;
    _destination = null;
    _allowRerouting = false;
    _lastReroute = null;
    _initialRequest?.cancel();
    _initialRequest = null;
    _cancelReroute();
    _lastFixEvent = null;
    _cancelCue();
  }

  @override
  void dispose() {
    _disposed = true;
    _clear();
    super.dispose();
  }
}
