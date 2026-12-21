import 'package:et_smartglass/core/router/app_router.dart';
import 'package:et_smartglass/features/voice/services/speech_input_service.dart';
import 'package:et_smartglass/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _PracticeInput implements ManagedVoiceInput {
  int uses = 0;

  @override
  Future<VoiceCommand?> listenForCommand() async {
    uses++;
    return VoiceCommand.navigate;
  }

  @override
  Future<String?> listenForQuestion() async => null;

  @override
  Future<void> cancel() async {}
}

void main() {
  testWidgets(
    'the guide requests practice explicitly and does not open a feature',
    (tester) async {
      final input = _PracticeInput();
      final router = createAppRouter(voiceInput: input);
      addTearDown(router.dispose);
      await tester.pumpWidget(ETSmartGlassApp(router: router));

      await tester.tap(find.text('Voice guide'));
      await tester.pumpAndSettle();
      expect(input.uses, 0);
      expect(find.text('Step 1 of 3. Find a command'), findsOneWidget);
      await tester.tap(find.text('Next step'));
      await tester.pumpAndSettle();
      expect(input.uses, 0);
      await tester.tap(find.text('Practice saying a command'));
      await tester.pumpAndSettle();
      expect(input.uses, 1);
      expect(
        find.text('Recognized navigate. Practice did not open the feature.'),
        findsOneWidget,
      );
      expect(find.text('Destination place name'), findsNothing);
      await tester.tap(find.text('Next step'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Finish voice guide'));
      await tester.pumpAndSettle();
      expect(find.text('Voice command'), findsOneWidget);
    },
  );
  testWidgets(
    'Home voice and device actions remain reachable at 200 percent text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 600);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final input = _PracticeInput();
      final router = createAppRouter(voiceInput: input);
      addTearDown(router.dispose);
      await tester.pumpWidget(ETSmartGlassApp(router: router));
      expect(find.byTooltip('Device Status'), findsOneWidget);
      expect(find.byTooltip('Settings'), findsOneWidget);
      final command = find.text('Voice command');
      await tester.ensureVisible(command);
      await tester.tap(command);
      await tester.pumpAndSettle();
      expect(input.uses, 1);
      expect(find.text('Destination place name'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
