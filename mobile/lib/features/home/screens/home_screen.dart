import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:et_smartglass/core/constants/route_constants.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('ET-SmartGlass'),
        actions: [
          IconButton(
            icon: const Icon(Icons.bluetooth),
            tooltip: 'Device Status',
            onPressed: () => context.push(RouteConstants.bluetooth),
          ),
          IconButton(
            icon: const Icon(Icons.settings),
            tooltip: 'Settings',
            onPressed: () => context.push(RouteConstants.settings),
          ),
        ],
      ),
      body: Semantics(
        label: 'Main menu. Choose a feature to begin.',
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('What would you like to do?',
                  style: theme.textTheme.headlineMedium, textAlign: TextAlign.center),
              const SizedBox(height: 32),
              _FeatureButton(icon: Icons.visibility,    label: 'Describe',  hint: 'Describe your surroundings using AI',               onTap: () => context.push(RouteConstants.describe)),
              _FeatureButton(icon: Icons.question_answer, label: 'Ask',     hint: 'Ask a question about what the camera sees',          onTap: () => context.push(RouteConstants.ask)),
              _FeatureButton(icon: Icons.text_fields,   label: 'Read',      hint: 'Read text from signs, labels, or documents',         onTap: () => context.push(RouteConstants.read)),
              _FeatureButton(icon: Icons.navigation,    label: 'Navigate',  hint: 'Get walking directions to a destination',            onTap: () => context.push(RouteConstants.navigation)),
              _FeatureButton(icon: Icons.camera_alt,    label: 'Camera',    hint: 'View or capture an image from the glasses camera',   onTap: () => context.push(RouteConstants.camera)),
            ],
          ),
        ),
      ),
    );
  }
}

class _FeatureButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final String hint;
  final VoidCallback onTap;

  const _FeatureButton({required this.icon, required this.label, required this.hint, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      hint: hint,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: ElevatedButton.icon(onPressed: onTap, icon: Icon(icon, size: 28), label: Text(label)),
      ),
    );
  }
}
