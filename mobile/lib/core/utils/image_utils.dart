import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:et_smartglass/core/constants/app_constants.dart';

/// Supported image formats accepted by the FastAPI backend.
enum SupportedImageFormat {
  jpeg('image/jpeg', 'jpg'),
  png('image/png', 'png'),
  webp('image/webp', 'webp');

  const SupportedImageFormat(this.mimeType, this.extension);
  final String mimeType;
  final String extension;
}

/// Validated image file paired with its detected MIME type and upload filename.
class ValidatedImageFile {
  final File file;
  final SupportedImageFormat format;
  final String filename;
  final int sizeBytes;

  const ValidatedImageFile({
    required this.file,
    required this.format,
    required this.filename,
    required this.sizeBytes,
  });

  String get mimeType => format.mimeType;
}

/// Result of client-side image format and size validation.
class ImageValidationResult {
  final ValidatedImageFile? image;
  final String? error;

  bool get isValid => error == null && image != null;

  const ImageValidationResult.valid(this.image) : error = null;
  const ImageValidationResult.invalid(this.error) : image = null;
}

/// Image picking, format detection, and size-validation helpers.
class ImageUtils {
  ImageUtils._();

  static final ImagePicker _picker = ImagePicker();

  /// Pick and resize an image using the smartphone camera.
  static Future<File?> pickFromCamera() async {
    final XFile? xFile = await _picker.pickImage(
      source: ImageSource.camera,
      imageQuality: AppConstants.imageQuality,
      maxWidth: AppConstants.targetImageWidth.toDouble(),
    );
    if (xFile == null) return null;
    return File(xFile.path);
  }

  /// Pick and resize an image from the device gallery.
  static Future<File?> pickFromGallery() async {
    final XFile? xFile = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: AppConstants.imageQuality,
      maxWidth: AppConstants.targetImageWidth.toDouble(),
    );
    if (xFile == null) return null;
    return File(xFile.path);
  }

  /// Returns true if the file is within the allowed 5 MB size limit.
  static Future<bool> isWithinSizeLimit(File file) async {
    final int sizeBytes = await file.length();
    return sizeBytes <= AppConstants.maxImageSizeBytes;
  }

  /// Detect JPEG, PNG, or WebP from leading magic bytes.
  static SupportedImageFormat? detectFormatFromBytes(List<int> bytes) {
    if (bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF) {
      return SupportedImageFormat.jpeg;
    }
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47 &&
        bytes[4] == 0x0D &&
        bytes[5] == 0x0A &&
        bytes[6] == 0x1A &&
        bytes[7] == 0x0A) {
      return SupportedImageFormat.png;
    }
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 && // R
        bytes[1] == 0x49 && // I
        bytes[2] == 0x46 && // F
        bytes[3] == 0x46 && // F
        bytes[8] == 0x57 && // W
        bytes[9] == 0x45 && // E
        bytes[10] == 0x42 && // B
        bytes[11] == 0x50) {
      return SupportedImageFormat.webp;
    }
    return null;
  }

  /// Validate existence, non-empty size, <= 5 MB limit, and actual magic bytes.
  static Future<ImageValidationResult> validateImageFile(File file) async {
    if (!file.existsSync()) {
      return const ImageValidationResult.invalid(
        'The selected image file could not be found.',
      );
    }

    final int sizeBytes = file.lengthSync();
    if (sizeBytes <= 0) {
      return const ImageValidationResult.invalid(
        'The selected image is empty. Please capture another photo.',
      );
    }
    if (sizeBytes > AppConstants.maxImageSizeBytes) {
      return const ImageValidationResult.invalid(
        'Image is too large (maximum 5 MB). Please choose a smaller image.',
      );
    }

    List<int> headerBytes;
    RandomAccessFile? raf;
    try {
      raf = file.openSync(mode: FileMode.read);
      headerBytes = raf.readSync(16);
    } catch (e) {
      debugPrint('ImageUtils.validateImageFile read error: $e');
      return const ImageValidationResult.invalid(
        'Could not read the selected image file.',
      );
    } finally {
      raf?.closeSync();
    }

    final format = detectFormatFromBytes(headerBytes);
    if (format == null) {
      return const ImageValidationResult.invalid(
        'Unsupported image format. Please select a JPEG, PNG, or WebP image.',
      );
    }

    final rawBase = p.basenameWithoutExtension(file.path);
    final safeBase = rawBase.isEmpty ? 'capture' : rawBase;
    final filename = '$safeBase.${format.extension}';

    return ImageValidationResult.valid(
      ValidatedImageFile(
        file: file,
        format: format,
        filename: filename,
        sizeBytes: sizeBytes,
      ),
    );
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
