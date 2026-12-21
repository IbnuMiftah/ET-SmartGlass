import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:et_smartglass/features/navigation/services/valhalla_pedestrian_routes.dart';
import 'package:et_smartglass/features/navigation/services/walking_navigation_ports.dart';

class RouteReadinessResult {
  final int stepCount;
  final int requestBytes;
  final int responseBytes;
  final Duration elapsed;

  const RouteReadinessResult({
    required this.stepCount,
    required this.requestBytes,
    required this.responseBytes,
    required this.elapsed,
  });
}

/// Sends a fixed pair of public map coordinates. There is no location source.
class RouteReadinessProbe {
  static final sampleStart = GeoPoint(9.04650, 38.75750);
  static final sampleFinish = GeoPoint(9.04800, 38.75830);
  static const maxResponseBytes = 2 * 1024 * 1024;
  static const endpointToleranceMeters = 100.0;

  final Uri endpoint;
  final Dio _dio;
  final bool _ownsDio;
  final Duration timeout;

  RouteReadinessProbe(
    this.endpoint, {
    Dio? dio,
    this.timeout = const Duration(seconds: 15),
  }) : _ownsDio = dio == null,
       _dio =
           dio ?? Dio(BaseOptions(connectTimeout: const Duration(seconds: 7))) {
    if (endpoint.scheme != 'https' ||
        endpoint.host.isEmpty ||
        !endpoint.hasAbsolutePath ||
        endpoint.hasQuery ||
        endpoint.hasFragment ||
        endpoint.userInfo.isNotEmpty ||
        endpoint.port < 1 ||
        endpoint.port > 65535) {
      throw ArgumentError('Use a configured HTTPS Valhalla route endpoint.');
    }
  }

  Future<RouteReadinessResult> run({required CancelToken cancel}) async {
    final watch = Stopwatch()..start();
    final body = jsonEncode(
      ValhallaPedestrianRoutes.requestBody(sampleStart, sampleFinish),
    );
    Future<RouteReadinessResult> exchange() async {
      final reply = await _dio.postUri<ResponseBody>(
        endpoint,
        data: body,
        cancelToken: cancel,
        options: Options(
          contentType: Headers.jsonContentType,
          responseType: ResponseType.stream,
          followRedirects: false,
          receiveTimeout: timeout,
          sendTimeout: timeout,
        ),
      );
      final bytes = <int>[];
      final response = reply.data;
      if (response == null) {
        throw const FormatException('Empty route response.');
      }
      await for (final chunk in response.stream) {
        if (bytes.length + chunk.length > maxResponseBytes) {
          cancel.cancel();
          throw const FormatException(
            'The route response exceeded the sample limit.',
          );
        }
        bytes.addAll(chunk);
      }
      final steps = ValhallaPedestrianRoutes.parseSteps(
        jsonDecode(utf8.decode(bytes)),
      );
      final first = steps.first.geometry.first;
      final last = steps.last.end;
      if (first.distanceTo(sampleStart) > endpointToleranceMeters ||
          last.distanceTo(sampleFinish) > endpointToleranceMeters ||
          !steps.any(
            (step) => step.geometry.first.distanceTo(step.end) >= 10,
          )) {
        throw const FormatException(
          'The route geometry does not match the sample journey.',
        );
      }
      return RouteReadinessResult(
        stepCount: steps.length,
        requestBytes: utf8.encode(body).length,
        responseBytes: bytes.length,
        elapsed: watch.elapsed,
      );
    }

    return exchange().timeout(
      timeout,
      onTimeout: () {
        cancel.cancel();
        throw TimeoutException('Route readiness request timed out.');
      },
    );
  }

  void dispose() {
    if (_ownsDio) _dio.close(force: true);
  }
}
