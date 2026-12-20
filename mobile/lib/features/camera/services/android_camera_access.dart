import 'package:flutter/services.dart';
import 'package:et_smartglass/features/camera/services/glasses_snapshot_client.dart';

typedef CameraWifiState = ({bool available, int revision});

abstract interface class CameraNetworkAccess {
  Stream<CameraWifiState> get wifiState;
  Future<void> openWifiSettings();
  Future<List<String>> discover(String serviceType);
  Future<void> cancelDiscovery();
  Future<({String address, int port})> resolve(String selection);
  Future<Uint8List> capture(Uri url, Duration timeout);
}

class AndroidCameraAccess implements CameraNetworkAccess {
  static const _methods = MethodChannel('et_smartglass/android_camera');
  static const _events = EventChannel('et_smartglass/camera_wifi');

  @override
  Stream<CameraWifiState> get wifiState =>
      _events.receiveBroadcastStream().map((event) {
        if (event case {
          'available': final bool available,
          'revision': final int revision,
        }) {
          return (available: available, revision: revision);
        }
        throw const FormatException('Invalid Android Wi-Fi status.');
      }).distinct();

  @override
  Future<void> openWifiSettings() => _methods.invokeMethod<void>('joinWifi');

  @override
  Future<List<String>> discover(String serviceType) async {
    return await _methods.invokeListMethod<String>('discover', {
          'type': serviceType,
        }) ??
        [];
  }

  @override
  Future<void> cancelDiscovery() =>
      _methods.invokeMethod<void>('cancelDiscovery');

  @override
  Future<({String address, int port})> resolve(String selection) async {
    final result = await _methods.invokeMapMethod<String, Object?>('resolve', {
      'name': selection,
    });
    if (result case {'address': final String address, 'port': final int port}) {
      return (address: address, port: port);
    }
    throw const FormatException('The selected service is unavailable.');
  }

  @override
  Future<Uint8List> capture(Uri url, Duration timeout) async {
    try {
      final bytes = await _methods.invokeMethod<Uint8List>('capture', {
        'url': url.toString(),
        'timeoutMs': timeout.inMilliseconds,
      });
      if (bytes != null) return bytes;
      throw const GlassesSnapshotException(
        'The glasses camera returned no image.',
      );
    } on PlatformException catch (error) {
      throw GlassesSnapshotException(
        error.code == 'camera_timeout'
            ? 'The glasses camera timed out.'
            : 'The glasses camera did not respond on local Wi-Fi.',
      );
    }
  }
}

Uri discoveredCameraUrl({
  required ({String address, int port}) service,
  required String path,
  required bool secure,
}) {
  final route = Uri.tryParse(path.trim());
  if (route == null ||
      !route.hasAbsolutePath ||
      route.hasAuthority ||
      route.hasScheme ||
      route.hasFragment ||
      route.hasQuery ||
      service.port < 1 ||
      service.port > 65535) {
    throw const FormatException('Enter a snapshot path such as /capture.');
  }
  final endpoint = Uri(
    scheme: secure ? 'https' : 'http',
    host: service.address,
    port: service.port,
    path: route.path,
  );
  if (!GlassesSnapshotClient.isAllowedEndpoint(endpoint)) {
    throw const FormatException(
      'The selected camera needs a local IPv4 address.',
    );
  }
  return endpoint;
}
