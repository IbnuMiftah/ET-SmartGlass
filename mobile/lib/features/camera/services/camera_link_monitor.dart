import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:et_smartglass/features/camera/services/android_camera_access.dart';
import 'package:et_smartglass/features/voice/services/voice_feedback_service.dart';

enum CameraLink { unknown, noWifi, available, confirmed, lost }

class CameraLinkMonitor extends ChangeNotifier {
  final VoiceFeedbackService? voice;
  late final StreamSubscription<CameraWifiState> _wifi;
  CameraLink status = CameraLink.unknown;
  CameraWifiState? _network;
  int _generation = 0;
  bool _wasConfirmed = false;
  bool _recovering = false;
  static const _source = 'camera-connectivity';

  CameraLinkMonitor(Stream<CameraWifiState> availability, {this.voice}) {
    _wifi = availability.listen(
      _wifiChanged,
      onError: (Object _) {
        _network = null;
        _generation++;
        _show(CameraLink.unknown);
      },
    );
  }

  String get message => switch (status) {
    CameraLink.unknown => 'Camera Wi-Fi status is unavailable.',
    CameraLink.noWifi => 'Connect to camera Wi-Fi or the shared local network.',
    CameraLink.available =>
      'Wi-Fi available. Capture a still to verify the camera.',
    CameraLink.confirmed => 'The glasses camera returned a valid still.',
    CameraLink.lost => 'The glasses camera is unavailable. Check camera Wi-Fi.',
  };

  void endpointChanged() {
    _generation++;
    _wasConfirmed = false;
    _recovering = false;
    voice?.cancelPendingBySource(_source);
    _show(switch (_network?.available) {
      true => CameraLink.available,
      false => CameraLink.noWifi,
      null => CameraLink.unknown,
    });
  }

  void _wifiChanged(CameraWifiState network) {
    if (network == _network) return;
    final alreadyKnown = _network != null;
    _network = network;
    if (alreadyKnown || !network.available) {
      _generation++;
      if (_wasConfirmed) failed();
    }
    if (!network.available) {
      if (!_wasConfirmed) _show(CameraLink.noWifi);
    } else if (status != CameraLink.confirmed) {
      _show(CameraLink.available);
    }
  }

  void Function(bool) beginCapture() {
    final generation = _generation;
    return (confirmed) {
      if (generation != _generation) return;
      if (confirmed) {
        if (_network?.available == false) return;
        _wasConfirmed = true;
        if (_recovering) {
          _speak(
            voice?.includesCueContext == true
                ? 'Glasses camera responding again. A new still was received.'
                : 'Glasses camera responding again.',
          );
        }
        _recovering = false;
        _show(CameraLink.confirmed);
      } else {
        failed();
      }
    };
  }

  void failed() {
    if (_wasConfirmed && !_recovering) {
      _recovering = true;
      _speak('Glasses camera unavailable.');
    }
    _show(CameraLink.lost);
  }

  void _speak(String text) =>
      unawaited(voice?.enqueue(text, sourceKey: _source));

  void _show(CameraLink next) {
    if (status == next) return;
    status = next;
    notifyListeners();
  }

  @override
  void dispose() {
    _generation++;
    unawaited(_wifi.cancel());
    voice?.cancelPendingBySource(_source);
    super.dispose();
  }
}
