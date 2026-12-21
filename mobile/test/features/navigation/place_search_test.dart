import 'dart:async';

import 'package:dio/dio.dart';
import 'package:et_smartglass/core/router/app_router.dart';
import 'package:et_smartglass/features/navigation/services/place_search.dart';
import 'package:et_smartglass/features/navigation/services/walking_navigation_controller.dart';
import 'package:et_smartglass/features/navigation/services/walking_navigation_ports.dart';
import 'package:et_smartglass/features/settings/services/device_settings.dart';
import 'package:et_smartglass/features/voice/models/voice_utterance.dart';
import 'package:et_smartglass/features/voice/services/speech_engine.dart';
import 'package:et_smartglass/features/voice/services/speech_input_service.dart';
import 'package:et_smartglass/features/voice/services/voice_feedback_service.dart';
import 'package:et_smartglass/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Places implements PlaceSearchSource {
  final searches = <String>[];
  final tokens = <CancelToken>[];
  final replies = <Completer<List<WalkingPlace>>>[];

  @override
  Future<List<WalkingPlace>> search(
    String query, {
    required CancelToken cancel,
  }) {
    searches.add(query);
    tokens.add(cancel);
    final result = Completer<List<WalkingPlace>>();
    replies.add(result);
    return result.future;
  }
}

class _Input implements ManagedVoiceInput, SpokenCommandInput {
  int commands = 0;

  @override
  Future<SpokenCommand?> listenForSpokenCommand() async {
    commands++;
    return SpokenCommand.parse('Navigate to Addis Ababa University');
  }

  @override
  Future<VoiceCommand?> listenForCommand() async => null;

  @override
  Future<String?> listenForQuestion() async => 'Sidist Kilo';

  @override
  Future<void> cancel() async {}
}

class _Location implements WalkingLocationSource {
  int requests = 0;

  @override
  Future<LocationFix> current() async {
    requests++;
    return LocationFix(GeoPoint(9.04, 38.75), 5, DateTime.now());
  }

  @override
  Stream<LocationFix> watch() => const Stream.empty();
}

class _Routes implements PedestrianRouteSource {
  GeoPoint? destination;

  @override
  Future<List<WalkingStep>> route(GeoPoint origin, GeoPoint destination) async {
    this.destination = destination;
    return const [];
  }
}

void main() {
  test(
    'old device settings remain compatible with an optional validated place provider',
    () {
      final old = DeviceSettings.decode(
        '{"camera":"http://192.168.1.4/still","timeout":8,"ble":"","walking":"https://route.example/route"}',
      );
      expect(old.cameraEndpoint?.host, '192.168.1.4');
      expect(old.placeSearchEndpoint, isNull);
      for (final invalid in [
        'http://search.example/search',
        'https://user@search.example/search',
        'https://search.example/search?key=secret',
      ]) {
        expect(
          () => DeviceSettings.validate(placeSearch: invalid),
          throwsFormatException,
        );
      }
      final settings = DeviceSettings.validate(
        placeSearch: 'https://search.example/search',
      );
      expect(
        DeviceSettings.decode(settings.encode()).placeSearchEndpoint,
        settings.placeSearchEndpoint,
      );
      expect(
        settings
            .withCamera(Uri.parse('https://192.168.1.4/still'))
            .placeSearchEndpoint,
        settings.placeSearchEndpoint,
      );
    },
  );

  test(
    'makes only opted-in provider requests with a rate limit and validates results',
    () async {
      var millis = 0;
      final dio = Dio();
      addTearDown(dio.close);
      final payloads = [
        '[{"display_name":"Campus, Addis Ababa","lat":"9.0465","lon":"38.7575"},{"display_name":"bad","lat":"NaN","lon":"0"}]',
        '[]',
        '[{"display_name":"bad","lat":"100","lon":"0"}]',
      ];
      var calls = 0;
      final provider = NominatimPlaceSearch(
        Uri.parse('https://search.example/search'),
        dio: dio,
        elapsedMs: () => millis,
      );
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            expect(request.followRedirects, isFalse);
            expect(request.headers['User-Agent'], startsWith('ET-SmartGlass/'));
            expect(request.uri.queryParameters, {
              'q': 'Addis Ababa University',
              'format': 'jsonv2',
              'limit': '5',
            });
            handler.resolve(
              Response(
                requestOptions: request,
                statusCode: 200,
                data: ResponseBody.fromString(payloads[calls++], 200),
              ),
            );
          },
        ),
      );

      Future<List<WalkingPlace>> search() =>
          provider.search(' Addis Ababa University ', cancel: CancelToken());
      final places = await search();
      expect(places.single.point.latitude, 9.0465);
      await expectLater(search(), throwsA(isA<PlaceSearchException>()));
      expect(calls, 1);
      millis += 1000;
      expect(await search(), isEmpty);
      millis += 1000;
      await expectLater(search(), throwsA(isA<PlaceSearchException>()));
      expect(calls, 3);
    },
  );

  testWidgets(
    'Home voice fills editable place text and an explicit choice and confirmation starts guidance',
    (tester) async {
      final input = _Input();
      final places = _Places();
      final location = _Location();
      final routes = _Routes();
      final router = createAppRouter(
        voiceInput: input,
        placeSearch: places,
        createNavigationController: () =>
            WalkingNavigationController(location: location, routes: routes),
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(ETSmartGlassApp(router: router));
      await tester.tap(find.text('Voice command'));
      await tester.pumpAndSettle();

      final field = find.byType(EditableText).first;
      expect(
        tester.widget<EditableText>(field).controller.text,
        'Addis Ababa University',
      );
      expect(router.routeInformationProvider.value.uri.query, isEmpty);
      expect(places.searches, isEmpty);
      expect(location.requests, 0);
      await tester.tap(find.text('Dictate place name'));
      await tester.pumpAndSettle();
      expect(tester.widget<EditableText>(field).controller.text, 'Sidist Kilo');
      expect(places.searches, isEmpty);

      final consent = find.text(
        'Send this place name to the configured search provider',
      );
      final search = find.text('Search for place');
      await tester.tap(consent);
      await tester.pump();
      await tester.tap(search);
      await tester.pump();
      expect(places.searches, ['Sidist Kilo']);
      await tester.enterText(field, 'Addis Ababa University');
      await tester.pump();
      expect(places.tokens.single.isCancelled, isTrue);
      places.replies.first.complete([
        WalkingPlace('Stale result', GeoPoint(9.04, 38.75)),
      ]);
      await tester.pump();
      expect(find.text('Stale result'), findsNothing);

      await tester.tap(consent);
      await tester.pump();
      await tester.tap(search);
      await tester.pump();
      final confirmed = GeoPoint(9.0465, 38.7575);
      places.replies.last.complete([
        WalkingPlace('University campus', confirmed),
      ]);
      await tester.pumpAndSettle();
      final result = find.text('University campus');
      await tester.ensureVisible(result);
      await tester.tap(result);
      await tester.pumpAndSettle();
      expect(find.text('Confirm walking destination'), findsOneWidget);
      expect(location.requests, 0);
      await tester.tap(find.text('Confirm and start'));
      await tester.pumpAndSettle();
      expect(location.requests, 1);
      expect(routes.destination, same(confirmed));
    },
  );

  testWidgets('Home microphone leaves an active safety warning alone', (
    tester,
  ) async {
    final engine = FakeSpeechEngine();
    final voice = VoiceFeedbackService(engine: engine);
    final input = _Input();
    final router = createAppRouter(voice: voice, voiceInput: input);
    addTearDown(router.dispose);
    addTearDown(voice.dispose);
    await voice.enqueue('Safety notice', priority: VoicePriority.safety);
    await tester.pumpWidget(ETSmartGlassApp(router: router));
    await tester.tap(find.text('Voice command'));
    await tester.pump();
    expect(input.commands, 0);
    expect(engine.activeText, 'Safety notice');
    expect(engine.stopCount, 0);
  });
}
