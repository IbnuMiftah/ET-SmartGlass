import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:et_smartglass/core/constants/app_constants.dart';

/// Utility helpers for image picking and validation before upload.
class ImageUtils {
  ImageUtils._();

  static final ImagePicker _picker = ImagePicker();

  /// Pick an image from the device camera.
  static Future<File?> pickFromCamera() async {
    final XFile? xFile = await _picker.pickImage(
      source: ImageSource.camera,
      imageQuality: AppConstants.imageQuality,
      maxWidth: AppConstants.targetImageWidth.toDouble(),
    );
    if (xFile == null) return null;
    return File(xFile.path);
  }

  /// Pick an image from the device gallery.
  static Future<File?> pickFromGallery() async {
    final XFile? xFile = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: AppConstants.imageQuality,
      maxWidth: AppConstants.targetImageWidth.toDouble(),
    );
    if (xFile == null) return null;
    return File(xFile.path);
  }

  /// Returns true if the file is within the allowed size limit.
  static Future<bool> isWithinSizeLimit(File file) async {
    final int sizeBytes = await file.length();
    return sizeBytes <= AppConstants.maxImageSizeBytes;
  }

  /// Returns the file size as a human-readable string.
  static Future<String> readableSize(File file) async {
    final int bytes = await file.length();
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  /// Reads image bytes from a file. Returns null on error.
  static Future<Uint8List?> toBytes(File file) async {
    try {
      return await file.readAsBytes();
    } catch (e) {
      debugPrint('ImageUtils.toBytes error: $e');
      return null;
    }
  }
}
