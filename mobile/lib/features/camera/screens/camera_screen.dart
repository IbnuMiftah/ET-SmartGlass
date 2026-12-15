import 'package:material_ui/material_ui.dart';

/// Camera screen — owned by Kalkidan (UI/capture triggers).
/// Camera-device Wi-Fi retrieval service is owned by Abdurahman Mifta.
class CameraScreen extends StatelessWidget {
  const CameraScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Camera')),
      body: const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Camera interface coming in Phase 3.\n\n'
            'Will integrate with the ESP32-CAM Wi-Fi retrieval service (Abdurahman).',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16),
          ),
        ),
      ),
    );
  }
}
