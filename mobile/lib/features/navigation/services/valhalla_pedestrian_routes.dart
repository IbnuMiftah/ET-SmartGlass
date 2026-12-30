import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:et_smartglass/features/navigation/services/walking_navigation_ports.dart';

/// Valhalla /route client. The request explicitly uses pedestrian costing.
class ValhallaPedestrianRoutes implements CancellablePedestrianRouteSource {
  static const maxResponseBytes = 2 * 1024 * 1024;
  static const _maxPoints = 30000;
  static const _maxManeuvers = 512;
  static const _maxLegs = 8;
  static const _timeout = Duration(seconds: 20);

  final Uri endpoint;
  final bool _ownsClient;
  final Dio _dio;

  ValhallaPedestrianRoutes(this.endpoint, {Dio? dio})
    : _ownsClient = dio == null,
      _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 8),
              sendTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 12),
              followRedirects: false,
            ),
          ) {
    if (endpoint.scheme != 'https' ||
        endpoint.host.isEmpty ||
        endpoint.userInfo.isNotEmpty ||
        !endpoint.hasAbsolutePath ||
        endpoint.hasQuery ||
        endpoint.hasFragment ||
        endpoint.port < 1 ||
        endpoint.port > 65535) {
      throw ArgumentError(
        'Walking routes require a configured HTTPS Valhalla route URL.',
      );
    }
  }

  @override
  Future<List<WalkingStep>> route(GeoPoint origin, GeoPoint destination) =>
      _request(origin, destination, CancelToken());

  @override
  Future<List<WalkingStep>> routeWithCancellation(
    GeoPoint origin,
    GeoPoint destination,
    WalkingRouteCancellation cancellation,
  ) {
    final token = CancelToken();
    if (cancellation.isCancelled) token.cancel();
    cancellation.whenCancelled.then((_) => token.cancel());
    return _request(origin, destination, token);
  }

  Future<List<WalkingStep>> _request(
    GeoPoint origin,
    GeoPoint destination,
    CancelToken token,
  ) => _fetch(origin, destination, token).timeout(
    _timeout,
    onTimeout: () {
      token.cancel();
      throw TimeoutException('The walking route request timed out.');
    },
  );

  Future<List<WalkingStep>> _fetch(
    GeoPoint origin,
    GeoPoint destination,
    CancelToken token,
  ) async {
    final response = await _dio.postUri<ResponseBody>(
      endpoint,
      data: requestBody(origin, destination),
      cancelToken: token,
      options: Options(
        responseType: ResponseType.stream,
        followRedirects: false,
      ),
    );
    return (await decodeResponse(response.data, token)).steps;
  }

  static Future<({List<WalkingStep> steps, int responseBytes})> decodeResponse(
    ResponseBody? response,
    CancelToken token,
  ) async {
    if (response == null) {
      throw const FormatException('Missing route response.');
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response.stream) {
      if (token.isCancelled) throw token.cancelError!;
      if (bytes.length + chunk.length > maxResponseBytes) {
        token.cancel();
        throw const FormatException(
          'The route response exceeded the size limit.',
        );
      }
      bytes.add(chunk);
    }
    if (token.isCancelled) throw token.cancelError!;
    final payload = bytes.takeBytes();
    return (
      steps: parseSteps(jsonDecode(utf8.decode(payload))),
      responseBytes: payload.length,
    );
  }

  void dispose() {
    if (_ownsClient) _dio.close(force: true);
  }

  static Map<String, Object> requestBody(
    GeoPoint origin,
    GeoPoint destination,
  ) => {
    'locations': [
      {'lat': origin.latitude, 'lon': origin.longitude},
      {'lat': destination.latitude, 'lon': destination.longitude},
    ],
    'costing': 'pedestrian',
    'shape_format': 'polyline6',
    'units': 'kilometers',
    'language': 'en-US',
  };

  static List<WalkingStep> parseSteps(Object? data) {
    if (data case {'trip': {'status': 0, 'legs': final List<Object?> legs}}) {
      if (legs.length > _maxLegs) {
        throw const FormatException('Too many walking route legs.');
      }
      final steps = <WalkingStep>[];
      var totalPoints = 0;
      var assignedPoints = 0;
      for (final leg in legs) {
        if (leg case {
          'shape': final String encoded,
          'maneuvers': final List<Object?> maneuvers,
        }) {
          if (steps.length + maneuvers.length > _maxManeuvers) {
            throw const FormatException('Too many walking maneuvers.');
          }
          final shape = _decodeShape(encoded, _maxPoints - totalPoints);
          totalPoints += shape.length;
          if (shape.isEmpty ||
              (steps.isNotEmpty &&
                  steps.last.end.distanceTo(shape.first) > 1)) {
            throw const FormatException('Disconnected walking route legs.');
          }
          var previousEnd = 0;
          for (final maneuver in maneuvers) {
            if (maneuver
                case {
                  'instruction': final String instruction,
                  'begin_shape_index': final int start,
                  'end_shape_index': final int end,
                }
                when start == previousEnd &&
                    end >= start &&
                    end < shape.length &&
                    instruction.length <= 1000 &&
                    instruction.trim().isNotEmpty) {
              previousEnd = end;
              assignedPoints += end - start + 1;
              if (assignedPoints > _maxPoints + _maxManeuvers) {
                throw const FormatException(
                  'Walking route geometry exceeded the limit.',
                );
              }
              steps.add(
                WalkingStep(instruction, shape.getRange(start, end + 1)),
              );
            } else {
              throw const FormatException('Invalid walking maneuver.');
            }
          }
          if (maneuvers.isEmpty || previousEnd != shape.length - 1) {
            throw const FormatException('Incomplete walking route geometry.');
          }
        } else {
          throw const FormatException('Missing walking route geometry.');
        }
      }
      // Valhalla ends with a zero-length arrival announcement. The controller
      // announces proximity to the destination using the final walking segment.
      if (steps.length > 1 && steps.last.geometry.length == 1) {
        steps.removeLast();
      }
      if (steps.isNotEmpty) return List.unmodifiable(steps);
    }
    throw const FormatException('No usable walking route returned.');
  }

  static List<GeoPoint> _decodeShape(String encoded, int remaining) {
    var index = 0;
    var latitude = 0;
    var longitude = 0;
    final points = <GeoPoint>[];

    int read() {
      var value = 0;
      for (var shift = 0; shift <= 30 && index < encoded.length; shift += 5) {
        final byte = encoded.codeUnitAt(index++) - 63;
        if (byte < 0 || byte > 63) break;
        value |= (byte & 31) << shift;
        if (byte < 32) return (value & 1) == 0 ? value >> 1 : ~(value >> 1);
      }
      throw const FormatException('Invalid walking route polyline.');
    }

    while (index < encoded.length) {
      if (points.length >= remaining) {
        throw const FormatException('Too many walking route points.');
      }
      latitude += read();
      longitude += read();
      points.add(GeoPoint(latitude / 1e6, longitude / 1e6));
    }
    return points;
  }
}
