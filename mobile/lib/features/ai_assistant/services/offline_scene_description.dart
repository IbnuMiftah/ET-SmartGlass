import 'package:flutter/services.dart';
import 'package:et_smartglass/core/utils/image_utils.dart';

class OfflineSceneDescription {
  final List<String> labels;
  final String text;

  const OfflineSceneDescription({this.labels = const [], this.text = ''});

  String get spokenDescription {
    final parts = <String>[];
    if (labels.isNotEmpty) {
      parts.add('This photo may show: ${labels.join(', ')}.');
    }
    if (text.isNotEmpty) {
      parts.add('Possible text: $text');
    }
    return parts.isEmpty
        ? 'I could not identify anything clearly. Try taking a new photo in better light.'
        : parts.join(' ');
  }
}

class AndroidOfflineSceneDescription {
  static const _channel = MethodChannel('et_smartglass/offline_scene');

  const AndroidOfflineSceneDescription();

  Future<OfflineSceneDescription> describe(ValidatedImageFile image) async {
    final data = await _channel
        .invokeMapMethod<String, Object?>('describe', {'path': image.file.path})
        .timeout(const Duration(seconds: 20));
    if (data == null) {
      throw const FormatException('Missing offline scene result.');
    }

    final labels = <String>[];
    final candidates = data['labels'];
    if (candidates is List<Object?>) {
      for (final candidate in candidates.whereType<String>().take(3)) {
        final label = _clean(candidate, 48).toLowerCase();
        if (label.isNotEmpty && !labels.contains(label)) labels.add(label);
      }
    }
    final text = data['text'];
    return OfflineSceneDescription(
      labels: labels,
      text: text is String ? _clean(text, 120) : '',
    );
  }

  String _clean(String text, int maxCharacters) {
    final clean = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    final characters = clean.runes.take(maxCharacters + 1).toList();
    return characters.length > maxCharacters
        ? '${String.fromCharCodes(characters.take(maxCharacters)).trimRight()}…'
        : clean;
  }
}
