import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:et_smartglass/features/navigation/services/valhalla_pedestrian_routes.dart';
import 'package:et_smartglass/features/navigation/services/walking_navigation_ports.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object> _route(String shape, List<Map<String, Object>> maneuvers) =>
    {
      'trip': {
        'status': 0,
        'legs': [
          {'shape': shape, 'maneuvers': maneuvers},
        ],
      },
    };

void main() {
  test(
    'live route client streams responses and cancels at the byte limit',
    () async {
      final dio = Dio();
      addTearDown(dio.close);
      CancelToken? token;
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            expect(request.responseType, ResponseType.stream);
            expect(request.followRedirects, isFalse);
            token = request.cancelToken;
            handler.resolve(
              Response<ResponseBody>(
                requestOptions: request,
                data: ResponseBody(
                  Stream.value(
                    Uint8List(ValhallaPedestrianRoutes.maxResponseBytes + 1),
                  ),
                  200,
                ),
              ),
            );
          },
        ),
      );
      final source = ValhallaPedestrianRoutes(
        Uri.parse('https://route.example/route'),
        dio: dio,
      );
      final from = GeoPoint(9.01, 38.74);
      final destination = GeoPoint(9.02, 38.75);
      await expectLater(source.route(from, destination), throwsFormatException);
      expect(token?.isCancelled, isTrue);
    },
  );

  test(
    'route parsing bounds decoded points and rejects overlapping large step spans',
    () {
      final move = {
        'instruction': 'Proceed.',
        'begin_shape_index': 0,
        'end_shape_index': 1,
      };
      expect(
        () => ValhallaPedestrianRoutes.parseSteps(_route('?' * 60002, [move])),
        throwsFormatException,
      );
      expect(
        () =>
            ValhallaPedestrianRoutes.parseSteps(_route('??o}@?', [move, move])),
        throwsFormatException,
      );
    },
  );
}
