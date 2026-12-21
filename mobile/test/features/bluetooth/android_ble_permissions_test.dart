import 'package:et_smartglass/features/bluetooth/services/android_glasses_ble_transport.dart';
import 'package:et_smartglass/features/bluetooth/services/glasses_ble_transport.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:permission_handler/permission_handler.dart';

void main() {
  test('only complete granted Android permission replies allow discovery', () {
    const requests = [Permission.bluetoothScan, Permission.bluetoothConnect];
    expect(
      () => AndroidGlassesBleTransport.validatePermissionResults(
        requests,
        const {},
        requiresLocation: false,
      ),
      throwsA(isA<GlassesBleException>()),
    );
    expect(
      () => AndroidGlassesBleTransport.validatePermissionResults(requests, {
        Permission.bluetoothScan: PermissionStatus.granted,
      }, requiresLocation: false),
      throwsA(isA<GlassesBleException>()),
    );
    expect(
      () => AndroidGlassesBleTransport.validatePermissionResults(requests, {
        Permission.bluetoothConnect: PermissionStatus.permanentlyDenied,
      }, requiresLocation: false),
      throwsA(
        isA<GlassesBleException>().having(
          (error) => error.message,
          'message',
          contains('Android settings'),
        ),
      ),
    );
    AndroidGlassesBleTransport.validatePermissionResults(requests, {
      Permission.bluetoothScan: PermissionStatus.granted,
      Permission.bluetoothConnect: PermissionStatus.granted,
    }, requiresLocation: false);
  });
}
