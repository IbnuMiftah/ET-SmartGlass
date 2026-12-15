import 'package:material_ui/material_ui.dart';

/// Navigation screen — GPS routing owned by Abdurahman Mifta.
/// This screen shell is owned by Kalkidan for UI layout and integration.
class NavigationScreen extends StatelessWidget {
  const NavigationScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Navigate')),
      body: const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Navigation coming in Phase 3.\n\n'
            'Will integrate with GPS pedestrian routing service (Abdurahman).',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16),
          ),
        ),
      ),
    );
  }
}
