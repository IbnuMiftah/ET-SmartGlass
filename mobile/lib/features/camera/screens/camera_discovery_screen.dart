import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:et_smartglass/features/camera/services/android_camera_access.dart';

class CameraDiscoveryScreen extends StatefulWidget {
  final CameraNetworkAccess network;
  final bool esp32Prototype;

  const CameraDiscoveryScreen({
    super.key,
    required this.network,
    this.esp32Prototype = false,
  });

  @override
  State<CameraDiscoveryScreen> createState() => _CameraDiscoveryScreenState();
}

class _CameraDiscoveryScreenState extends State<CameraDiscoveryScreen> {
  late final _type = TextEditingController(
    text: widget.esp32Prototype ? '_etglass._tcp' : '',
  );
  late final _path = TextEditingController(
    text: widget.esp32Prototype ? '/snapshot.jpg' : '',
  );
  List<String> _services = [];
  String? _message;
  bool _busy = false;
  bool _searching = false;
  late bool _https = !widget.esp32Prototype;

  Future<void> _join() async {
    try {
      await widget.network.openWifiSettings();
    } on Exception {
      if (mounted) setState(() => _message = 'Open Wi-Fi in Android settings.');
    }
  }

  Future<void> _discover() async {
    final type = _type.text.trim();
    if (!RegExp(r'^_[A-Za-z0-9-]{1,15}\._tcp\.?$').hasMatch(type)) {
      setState(() => _message = 'Enter the camera’s DNS-SD TCP service type.');
      return;
    }
    setState(() {
      _busy = true;
      _searching = true;
      _message = 'Searching local services…';
      _services = [];
    });
    try {
      final results = await widget.network.discover(type);
      if (mounted) {
        setState(() {
          _services = results;
          _message = results.isEmpty
              ? 'No matching services. Check the network or enter the camera address manually.'
              : 'Choose the camera’s advertised service.';
        });
      }
    } on Exception {
      if (mounted) {
        setState(
          () =>
              _message = 'Discovery failed. Enter the camera address manually.',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _searching = false;
        });
      }
    }
  }

  Future<void> _select(String name) async {
    final path = _path.text;
    final secure = _https;
    setState(() => _busy = true);
    try {
      final service = await widget.network.resolve(name);
      final url = discoveredCameraUrl(
        service: service,
        path: path,
        secure: secure,
      );
      if (mounted) Navigator.of(context).pop(url);
    } on FormatException catch (error) {
      if (mounted) setState(() => _message = error.message);
    } on Exception {
      if (mounted) {
        setState(
          () => _message =
              'The service could not be resolved to a local camera address.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancelSearch() async {
    try {
      await widget.network.cancelDiscovery();
    } on Exception {
      // Android also expires a discovery after its short deadline.
    }
  }

  @override
  void dispose() {
    if (_searching) unawaited(_cancelSearch());
    _type.dispose();
    _path.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Find a local camera')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            OutlinedButton(
              onPressed: _busy ? null : _join,
              child: const Text('Open Android Wi-Fi settings'),
            ),
            TextField(
              controller: _type,
              enabled: !_busy,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Camera service type',
                hintText: '_http._tcp',
              ),
            ),
            TextField(
              controller: _path,
              enabled: !_busy,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Snapshot path',
                hintText: '/capture',
              ),
            ),
            SwitchListTile(
              title: const Text('Use HTTPS'),
              value: _https,
              onChanged: _busy
                  ? null
                  : (value) => setState(() => _https = value),
            ),
            ElevatedButton(
              onPressed: _busy ? null : _discover,
              child: const Text('Search local services'),
            ),
            if (_message case final message?)
              Semantics(liveRegion: true, child: Text(message)),
            for (final name in _services)
              OutlinedButton(
                onPressed: _busy ? null : () => _select(name),
                child: Text(name),
              ),
          ],
        ),
      ),
    );
  }
}
