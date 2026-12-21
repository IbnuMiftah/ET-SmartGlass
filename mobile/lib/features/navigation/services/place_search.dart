import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:et_smartglass/core/constants/app_constants.dart';
import 'package:et_smartglass/features/navigation/services/walking_navigation_ports.dart';

class WalkingPlace {
  final String name;
  final GeoPoint point;

  const WalkingPlace(this.name, this.point);
}

class PlaceSearchException implements Exception {
  final String message;

  const PlaceSearchException(this.message);
}

abstract interface class PlaceSearchSource {
  Future<List<WalkingPlace>> search(
    String query, {
    required CancelToken cancel,
  });
}

class NominatimPlaceSearch implements PlaceSearchSource {
  static const maxQueryLength = 120;
  static const _responseLimit = 256 * 1024;
  static const attribution =
      '© OpenStreetMap contributors · openstreetmap.org/copyright';

  final Uri endpoint;
  final Dio _dio;
  final bool _ownsClient;
  final Duration timeout;
  final int Function() _elapsedMs;
  int? _lastRequest;
  bool _pending = false;

  NominatimPlaceSearch(
    this.endpoint, {
    Dio? dio,
    this.timeout = const Duration(seconds: 10),
    int Function()? elapsedMs,
  }) : _ownsClient = dio == null,
       _dio =
           dio ?? Dio(BaseOptions(connectTimeout: const Duration(seconds: 5))),
       _elapsedMs = elapsedMs ?? _monotonicClock() {
    if (!isValidEndpoint(endpoint)) {
      throw ArgumentError('Use an HTTPS Nominatim-compatible search endpoint.');
    }
  }

  static bool isValidEndpoint(Uri uri) =>
      uri.scheme == 'https' &&
      uri.host.isNotEmpty &&
      uri.hasAbsolutePath &&
      uri.userInfo.isEmpty &&
      !uri.hasQuery &&
      !uri.hasFragment &&
      uri.port >= 1 &&
      uri.port <= 65535;

  static int Function() _monotonicClock() {
    final watch = Stopwatch()..start();
    return () => watch.elapsedMilliseconds;
  }

  @override
  Future<List<WalkingPlace>> search(
    String query, {
    required CancelToken cancel,
  }) async {
    final name = query.trim();
    if (name.isEmpty || name.length > maxQueryLength) {
      throw const PlaceSearchException(
        'Enter a place name between 1 and 120 characters.',
      );
    }
    final now = _elapsedMs();
    final last = _lastRequest;
    if (_pending || (last != null && now - last < 1000)) {
      throw const PlaceSearchException('Wait a moment before searching again.');
    }
    if (cancel.isCancelled) return const [];
    _pending = true;
    _lastRequest = now;
    try {
      return await _fetch(name, cancel).timeout(
        timeout,
        onTimeout: () {
          cancel.cancel();
          throw const PlaceSearchException('Place search timed out.');
        },
      );
    } on DioException catch (error) {
      if (error.response?.statusCode == 429) {
        throw const PlaceSearchException(
          'The place provider is limiting requests. Try again later.',
        );
      }
      throw const PlaceSearchException(
        'Place search is unavailable. Check the provider or enter coordinates.',
      );
    } on FormatException {
      throw const PlaceSearchException(
        'The provider returned invalid place results.',
      );
    } finally {
      _pending = false;
    }
  }

  Future<List<WalkingPlace>> _fetch(String name, CancelToken cancel) async {
    final reply = await _dio.getUri<ResponseBody>(
      endpoint.replace(
        queryParameters: {'q': name, 'format': 'jsonv2', 'limit': '5'},
      ),
      cancelToken: cancel,
      options: Options(
        responseType: ResponseType.stream,
        followRedirects: false,
        receiveTimeout: timeout,
        headers: {
          'Accept': 'application/json',
          'User-Agent':
              'ET-SmartGlass/${AppConstants.appVersion} (pedestrian place search)',
        },
      ),
    );
    final response = reply.data;
    if (response == null) throw const FormatException();
    final bytes = <int>[];
    await for (final chunk in response.stream) {
      if (bytes.length + chunk.length > _responseLimit) {
        cancel.cancel();
        throw const FormatException();
      }
      bytes.addAll(chunk);
    }
    final decoded = jsonDecode(utf8.decode(bytes));
    if (decoded is! List) throw const FormatException();
    final places = <WalkingPlace>[];
    final seen = <(String, double, double)>{};
    for (final row in decoded.take(5)) {
      if (row case {
        'display_name': final String text,
        'lat': final String lat,
        'lon': final String lon,
      }) {
        final name = text.replaceAll(RegExp(r'[\x00-\x1f\x7f]'), ' ').trim();
        final latitude = double.tryParse(lat);
        final longitude = double.tryParse(lon);
        if (name.isEmpty ||
            name.length > 512 ||
            latitude == null ||
            longitude == null) {
          continue;
        }
        try {
          final point = GeoPoint(latitude, longitude);
          if (seen.add((name, latitude, longitude))) {
            places.add(WalkingPlace(name, point));
          }
        } on ArgumentError {
          continue;
        }
      }
    }
    if (decoded.isNotEmpty && places.isEmpty) throw const FormatException();
    return List.unmodifiable(places);
  }

  void dispose() {
    if (_ownsClient) _dio.close(force: true);
  }
}
