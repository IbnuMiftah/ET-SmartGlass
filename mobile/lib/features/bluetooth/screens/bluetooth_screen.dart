import 'package:flutter/material.dart';

/// Bluetooth status screen — BLE service owned by Abdurahman Mifta.
/// This screen shell is owned by Kalkidan for UI layout and status display.
class BluetoothScreen extends StatelessWidget {
  const BluetoothScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Device Status')),
      body: const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.bluetooth_disabled, size: 64, color: Colors.grey),
              SizedBox(height: 16),
              Text(
                'No glasses connected.',
                style: TextStyle(fontSize: 20),
              ),
              SizedBox(height: 8),
              Text(
                'BLE connection service coming in Phase 3 (Abdurahman).',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: Colors.grey),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
