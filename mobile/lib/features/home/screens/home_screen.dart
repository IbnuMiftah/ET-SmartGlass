import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:et_smartglass/core/constants/route_constants.dart';
import 'package:et_smartglass/core/services/api_service.dart';
import 'package:et_smartglass/models/health_response.dart';

class HomeScreen extends StatefulWidget {
  final ApiService? apiService;

  const HomeScreen({super.key, this.apiService});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  ApiService get _api => widget.apiService ?? ApiService.instance;

  bool _checkingHealth = false;
  HealthResponse? _health;
  String? _healthError;

  Future<void> _checkBackendHealth() async {
    if (_checkingHealth) return;
    setState(() {
      _checkingHealth = true;
      _healthError = null;
    });

    final result = await _api.checkHealth();
    if (!mounted) return;

    setState(() {
      _checkingHealth = false;
      if (result.isSuccess) {
        _health = result.data;
        _healthError = null;
      } else {
        _health = null;
        _healthError = result.error ?? 'Backend unavailable.';
      }
    });
  }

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
      body: SafeArea(
        child: Semantics(
          label: 'Main menu. Choose a feature to begin.',
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'What would you like to do?',
                  style: theme.textTheme.headlineMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                _BackendStatusCard(
                  checking: _checkingHealth,
                  health: _health,
                  error: _healthError,
                  onCheck: _checkBackendHealth,
                ),
                const SizedBox(height: 24),
                _FeatureButton(
                  icon: Icons.visibility,
                  label: 'Describe',
                  hint: 'Describe your surroundings using AI',
                  onTap: () => context.push(RouteConstants.describe),
                ),
                _FeatureButton(
                  icon: Icons.question_answer,
                  label: 'Ask',
                  hint: 'Ask a question about what the camera sees',
                  onTap: () => context.push(RouteConstants.ask),
                ),
                _FeatureButton(
                  icon: Icons.text_fields,
                  label: 'Read',
                  hint: 'Read text from signs, labels, or documents',
                  onTap: () => context.push(RouteConstants.read),
                ),
                _FeatureButton(
                  icon: Icons.navigation,
                  label: 'Navigate',
                  hint: 'Get walking directions to a destination',
                  onTap: () => context.push(RouteConstants.navigation),
                ),
                _FeatureButton(
                  icon: Icons.camera_alt,
                  label: 'Camera',
                  hint: 'View or capture an image from the glasses camera',
                  onTap: () => context.push(RouteConstants.camera),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BackendStatusCard extends StatelessWidget {
  final bool checking;
  final HealthResponse? health;
  final String? error;
  final VoidCallback onCheck;

  const _BackendStatusCard({
    required this.checking,
    required this.health,
    required this.error,
    required this.onCheck,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final String statusText;
    final IconData statusIcon;
    final Color statusColor;

    if (checking) {
      statusText = 'Checking backend connection...';
      statusIcon = Icons.sync;
      statusColor = theme.colorScheme.primary;
    } else if (health != null && health!.isHealthy) {
      statusText = 'Connected: ${health!.application} (v${health!.version})';
      statusIcon = Icons.cloud_done;
      statusColor = theme.colorScheme.secondary;
    } else if (error != null) {
      statusText = error!;
      statusIcon = Icons.cloud_off;
      statusColor = theme.colorScheme.error;
    } else {
      statusText = 'Backend status not checked yet.';
      statusIcon = Icons.cloud_queue;
      statusColor = theme.colorScheme.onSurface.withValues(alpha: 0.8);
    }

    return Semantics(
      liveRegion: true,
      label: 'Backend status: $statusText',
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(statusIcon, color: statusColor, size: 28),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      statusText,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: statusColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Semantics(
                button: true,
                label: 'Check backend connection',
                child: OutlinedButton(
                  onPressed: checking ? null : onCheck,
                  child: Text(checking ? 'Checking...' : 'Check Connection'),
                ),
              ),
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

  const _FeatureButton({
    required this.icon,
    required this.label,
    required this.hint,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      hint: hint,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: ElevatedButton.icon(
          onPressed: onTap,
          icon: Icon(icon, size: 28),
          label: Text(label),
        ),
      ),
    );
  }
}
