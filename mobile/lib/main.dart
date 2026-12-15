import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'core/router/app_router.dart';
import 'core/services/database_service.dart';
import 'core/services/tts_service.dart';
import 'core/theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final highContrastNotifier = ValueNotifier<bool>(false);
  try {
    highContrastNotifier.value =
        await DatabaseService.instance.isHighContrastEnabled();
  } catch (e) {
    debugPrint('Startup preference load skipped: $e');
  }

  // Initialize TTS engine early so first speak() has no delay
  try {
    await TtsService.instance.init();
  } catch (e) {
    debugPrint('TTS init skipped: $e');
  }

  runApp(
    ETSmartGlassApp(
      highContrastNotifier: highContrastNotifier,
      router: createAppRouter(highContrastNotifier: highContrastNotifier),
    ),
  );
}

class ETSmartGlassApp extends StatelessWidget {
  final ValueNotifier<bool>? highContrastNotifier;
  final GoRouter? router;

  const ETSmartGlassApp({
    super.key,
    this.highContrastNotifier,
    this.router,
  });

  @override
  Widget build(BuildContext context) {
    final activeRouter = router ?? appRouter;
    final notifier = highContrastNotifier;

    if (notifier == null) {
      return MaterialApp.router(
        title: 'ET-SmartGlass',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.darkTheme,
        routerConfig: activeRouter,
      );
    }

    return ValueListenableBuilder<bool>(
      valueListenable: notifier,
      builder: (_, highContrast, __) {
        return MaterialApp.router(
          title: 'ET-SmartGlass',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.themeFor(highContrast: highContrast),
          routerConfig: activeRouter,
        );
      },
    );
  }
}
