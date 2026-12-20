import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:et_smartglass/features/navigation/screens/route_readiness_screen.dart';
import 'package:et_smartglass/features/navigation/services/route_readiness_probe.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final endpoint = Uri.parse('https://routes.example/route');

  test(
    'uses fixed sample coordinates and reports measured request and response sizes',
    () async {
      final dio = Dio();
      addTearDown(dio.close);
      final payload = jsonEncode({
        'trip': {
          'status': 0,
          'legs': [
            {
              'shape': 'g}cgPwfq|hAw|A_q@',
              'maneuvers': [
                {
                  'instruction': 'Walk toward the destination.',
                  'begin_shape_index': 0,
                  'end_shape_index': 1,
                },
              ],
            },
          ],
        },
      });
      String? sent;
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            expect(request.uri, endpoint);
            expect(request.followRedirects, isFalse);
            sent = request.data as String;
            final body = jsonDecode(sent!) as Map<String, dynamic>;
            expect(body['costing'], 'pedestrian');
            expect(body['locations'], [
              {
                'lat': RouteReadinessProbe.sampleStart.latitude,
                'lon': RouteReadinessProbe.sampleStart.longitude,
              },
              {
                'lat': RouteReadinessProbe.sampleFinish.latitude,
                'lon': RouteReadinessProbe.sampleFinish.longitude,
              },
            ]);
            handler.resolve(
              Response(
                requestOptions: request,
                statusCode: 200,
                data: ResponseBody.fromString(payload, 200),
              ),
            );
          },
        ),
      );

      final probe = RouteReadinessProbe(endpoint, dio: dio);
      final result = await probe.run(cancel: CancelToken());
      expect(result.stepCount, 1);
      expect(result.requestBytes, utf8.encode(sent!).length);
      expect(result.responseBytes, utf8.encode(payload).length);
      expect(result.elapsed, greaterThanOrEqualTo(Duration.zero));
    },
  );

  test(
    'rejects a syntactically valid route unrelated to the sample area',
    () async {
      final dio = Dio();
      addTearDown(dio.close);
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            handler.resolve(
              Response(
                requestOptions: request,
                statusCode: 200,
                data: ResponseBody.fromString(
                  jsonEncode({
                    'trip': {
                      'status': 0,
                      'legs': [
                        {
                          'shape': '??o}@?',
                          'maneuvers': [
                            {
                              'instruction': 'Walk north.',
                              'begin_shape_index': 0,
                              'end_shape_index': 1,
                            },
                          ],
                        },
                      ],
                    },
                  }),
                  200,
                ),
              ),
            );
          },
        ),
      );
      await expectLater(
        RouteReadinessProbe(endpoint, dio: dio).run(cancel: CancelToken()),
        throwsFormatException,
      );
    },
  );

  testWidgets(
    'requires explicit per-request consent and never requests on opening',
    (tester) async {
      var requests = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: RouteReadinessScreen(
            endpoint: endpoint,
            check: (_) async {
              requests++;
              return const RouteReadinessResult(
                stepCount: 3,
                requestBytes: 90,
                responseBytes: 550,
                elapsed: Duration(milliseconds: 200),
              );
            },
          ),
        ),
      );
      final check = find.text('Check sample walking route');
      await tester.tap(check);
      await tester.pump();
      expect(requests, 0);

      await tester.tap(
        find.text('Send these sample coordinates to this provider'),
      );
      await tester.pump();
      await tester.tap(check);
      await tester.pumpAndSettle();
      expect(requests, 1);
      expect(find.text('Response body 550 bytes'), findsOneWidget);
      await tester.tap(check);
      await tester.pump();
      expect(requests, 1);
    },
  );
}
