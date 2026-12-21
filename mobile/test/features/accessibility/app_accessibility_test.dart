import 'package:et_smartglass/core/router/app_router.dart';
import 'package:et_smartglass/core/theme/app_theme.dart';
import 'package:et_smartglass/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

double _contrast(Color a, Color b) {
  final first = a.computeLuminance() + .05;
  final second = b.computeLuminance() + .05;
  return first > second ? first / second : second / first;
}

void main() {
  test(
    'both palettes keep accent text readable and show a wider focus border',
    () {
      for (final theme in [
        AppTheme.darkTheme,
        AppTheme.highContrastDarkTheme,
      ]) {
        final scheme = theme.colorScheme;
        for (final accent in [scheme.primary, scheme.secondary, scheme.error]) {
          expect(_contrast(accent, scheme.surface), greaterThan(4.5));
        }
        expect(_contrast(scheme.primary, scheme.onPrimary), greaterThan(4.5));
        final side = theme.outlinedButtonTheme.style!.side!;
        expect(
          side.resolve({WidgetState.focused})!.width,
          greaterThan(side.resolve({})!.width),
        );
      }
    },
  );

  testWidgets(
    'larger app text respects higher system scaling and Navigate remains reachable',
    (tester) async {
      tester.view.physicalSize = const Size(320, 600);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final large = ValueNotifier(true);
      final highContrast = ValueNotifier(true);
      final router = createAppRouter();
      addTearDown(large.dispose);
      addTearDown(highContrast.dispose);
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ETSmartGlassApp(
          router: router,
          largeTextNotifier: large,
          highContrastNotifier: highContrast,
        ),
      );
      final navigate = find.text('Navigate');
      expect(MediaQuery.textScalerOf(tester.element(navigate)).scale(20), 40);
      await tester.ensureVisible(navigate);
      await tester.tap(navigate);
      await tester.pumpAndSettle();
      expect(find.text('Destination place name'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
