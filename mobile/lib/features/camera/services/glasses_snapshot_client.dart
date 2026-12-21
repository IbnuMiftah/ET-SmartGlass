import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:et_smartglass/core/constants/app_constants.dart';
import 'package:et_smartglass/core/services/performance_metrics.dart';
import 'package:et_smartglass/core/services/integration_interfaces.dart';
import 'package:et_smartglass/core/utils/image_utils.dart';

class GlassesSnapshotException implements Exception {
  final String message;

  const GlassesSnapshotException(this.message);
}

/// Requests one fresh still from an explicitly configured local camera.
/// The caller owns the returned temporary file.
class GlassesSnapshotClient implements CameraImageSource {
  static const _maxImagePixels = 16000000;
  static const _maxImageSide = 8192;
  final Uri endpoint;
  final Duration timeout;
  final PerformanceMetrics? metrics;
  final Future<Uint8List> Function(Uri, Duration)? networkDownload;
  final void Function(bool) Function()? monitorCapture;
  final _ownedFiles = <String>{};

  GlassesSnapshotClient(
    this.endpoint, {
    this.timeout = const Duration(seconds: 8),
    this.networkDownload,
    this.monitorCapture,
    this.metrics,
  }) {
    if (!isAllowedEndpoint(endpoint)) {
      throw ArgumentError('Use a local IPv4 HTTP or HTTPS snapshot URL.');
    }
  }

  static bool isAllowedEndpoint(Uri endpoint) {
    if ((endpoint.scheme != 'http' && endpoint.scheme != 'https') ||
        endpoint.userInfo.isNotEmpty ||
        endpoint.hasFragment ||
        endpoint.hasQuery ||
        endpoint.port < 1 ||
        endpoint.port > 65535 ||
        !endpoint.hasAbsolutePath) {
      return false;
    }
    final ip = InternetAddress.tryParse(endpoint.host);
    if (ip == null || ip.type != InternetAddressType.IPv4) return false;
    final bytes = ip.rawAddress;
    return ip.isLoopback ||
        ip.isLinkLocal ||
        bytes[0] == 10 ||
        (bytes[0] == 172 && bytes[1] >= 16 && bytes[1] <= 31) ||
        (bytes[0] == 192 && bytes[1] == 168);
  }

  @override
  Future<File> captureSnapshot() async {
    final started = metrics?.mark();
    final download = networkDownload;
    final client = download == null
        ? (HttpClient()..connectionTimeout = timeout)
        : null;
    client?.findProxy = (_) => 'DIRECT';
    final report = monitorCapture?.call();
    var confirmed = false;
    var saved = false;
    try {
      final bytes =
          await (client != null
                  ? _download(client)
                  : download!(endpoint, timeout))
              .timeout(
                timeout,
                onTimeout: () => throw const GlassesSnapshotException(
                  'The glasses camera timed out.',
                ),
              );
      final format = ImageUtils.detectFormatFromBytes(bytes);
      if (format == null) {
        throw const GlassesSnapshotException(
          'The glasses camera returned an unsupported image.',
        );
      }
      if (bytes.length > AppConstants.maxImageSizeBytes) {
        throw const GlassesSnapshotException(
          'The glasses image exceeds the 5 MB limit.',
        );
      }
      await _verifyImage(bytes);
      confirmed = true;

      final directory = await Directory.systemTemp.createTemp(
        'glasses-snapshot-',
      );
      final file = File.fromUri(
        directory.uri.resolve('snapshot.${format.extension}'),
      );
      try {
        await file.writeAsBytes(bytes, flush: true);
        _ownedFiles.add(file.path);
        saved = true;
        return file;
      } on FileSystemException {
        await directory.delete(recursive: true);
        rethrow;
      }
    } on IOException {
      throw const GlassesSnapshotException(
        'The glasses camera could not be reached or its image could not be saved.',
      );
    } finally {
      client?.close(force: true);
      report?.call(confirmed);
      metrics?.finish(
        PerformanceMetric.cameraCapture,
        started,
        successful: saved,
      );
    }
  }

  /// Removes only a temporary still previously created by this client.
  Future<void> release(File file) async {
    if (!_ownedFiles.remove(file.path)) return;
    try {
      await file.parent.delete(recursive: true);
    } on FileSystemException {
      // Android may already have reclaimed the temporary directory.
    }
  }

  Future<Uint8List> _download(HttpClient client) async {
    final request = await client.getUrl(endpoint);
    request.followRedirects = false;
    request.headers
      ..set(HttpHeaders.acceptHeader, 'image/jpeg, image/png, image/webp')
      ..set(HttpHeaders.cacheControlHeader, 'no-cache, no-store');
    final response = await request.close();
    if (response.statusCode != HttpStatus.ok) {
      throw const GlassesSnapshotException(
        'The glasses camera did not return a still image.',
      );
    }

    const maxBytes = AppConstants.maxImageSizeBytes;
    if (response.contentLength > maxBytes) {
      throw const GlassesSnapshotException(
        'The glasses image exceeds the 5 MB limit.',
      );
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response) {
      if (bytes.length + chunk.length > maxBytes) {
        throw const GlassesSnapshotException(
          'The glasses image exceeds the 5 MB limit.',
        );
      }
      bytes.add(chunk);
    }
    return bytes.takeBytes();
  }

  Future<void> _verifyImage(Uint8List bytes) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    ui.ImageDescriptor? descriptor;
    ui.Codec? codec;
    try {
      descriptor = await ui.ImageDescriptor.encoded(buffer);
      if (descriptor.width <= 0 ||
          descriptor.height <= 0 ||
          descriptor.width > _maxImageSide ||
          descriptor.height > _maxImageSide ||
          descriptor.width * descriptor.height > _maxImagePixels) {
        throw const GlassesSnapshotException(
          'The glasses image resolution is too large.',
        );
      }
      codec = await descriptor.instantiateCodec(
        targetWidth: descriptor.width >= descriptor.height ? 128 : null,
        targetHeight: descriptor.height > descriptor.width ? 128 : null,
      );
      if (codec.frameCount != 1) {
        throw const GlassesSnapshotException(
          'The glasses camera must return a single still frame.',
        );
      }
      final frame = await codec.getNextFrame();
      frame.image.dispose();
    } on Exception catch (error) {
      if (error is GlassesSnapshotException) rethrow;
      throw const GlassesSnapshotException(
        'The glasses camera returned a damaged image.',
      );
    } finally {
      codec?.dispose();
      descriptor?.dispose();
      buffer.dispose();
    }
  }
}
