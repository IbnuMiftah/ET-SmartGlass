import 'dart:io';
import 'package:flutter/material.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:et_smartglass/core/services/database_service.dart';
import 'package:et_smartglass/core/services/tts_service.dart';
import 'package:et_smartglass/core/utils/image_utils.dart';
import 'package:et_smartglass/models/ai_responses.dart';
import 'package:et_smartglass/widgets/image_source_dialog.dart';
import 'package:et_smartglass/widgets/result_card.dart';

class ReadScreen extends StatefulWidget {
  final DatabaseService? databaseService;
  final Future<File?> Function(ImageSource)? imagePicker;
  final Future<ReadResponse> Function(ValidatedImageFile)? ocrRecognizer;

  const ReadScreen({
    super.key,
    this.databaseService,
    this.imagePicker,
    this.ocrRecognizer,
  });

  @override
  State<ReadScreen> createState() => _ReadScreenState();
}

class _ReadScreenState extends State<ReadScreen> {
  DatabaseService get _db => widget.databaseService ?? DatabaseService.instance;

  ValidatedImageFile? _validatedImage;
  String? _extractedText;
  String? _error;
  bool _loading = false;

  TextRecognizer? _recognizer;

  TextRecognizer _getRecognizer() {
    // Google ML Kit v0.13.1 supports Latin, Chinese, Devanagari, Japanese, Korean;
    // Amharic/Ethiopic (Ge'ez) script is not supported by this on-device recognizer.
    return _recognizer ??= TextRecognizer(script: TextRecognitionScript.latin);
  }

  @override
  void dispose() {
    _recognizer?.close();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    final picker = widget.imagePicker;
    final File? file = picker != null
        ? await picker(source)
        : (source == ImageSource.camera
            ? await ImageUtils.pickFromCamera()
            : await ImageUtils.pickFromGallery());

    if (!mounted || file == null) return;

    final validation = await ImageUtils.validateImageFile(file);
    if (!mounted) return;

    if (!validation.isValid) {
      setState(() => _error = validation.error);
      return;
    }

    setState(() {
      _validatedImage = validation.image;
      _extractedText = null;
      _error = null;
    });
  }

  Future<ReadResponse> _runLocalOcr(ValidatedImageFile image) async {
    final customRecognizer = widget.ocrRecognizer;
    if (customRecognizer != null) {
      return customRecognizer(image);
    }
    final stopwatch = Stopwatch()..start();
    final inputImage = InputImage.fromFile(image.file);
    final recognized = await _getRecognizer().processImage(inputImage);
    stopwatch.stop();

    final cleaned = recognized.text.trim();
    return ReadResponse(
      status: 'success',
      extractedText: cleaned,
      hasText: cleaned.isNotEmpty,
      processingTimeMs: stopwatch.elapsedMilliseconds,
    );
  }

  Future<void> _recognizeText() async {
    final image = _validatedImage;
    if (image == null || _loading) return;

    setState(() {
      _loading = true;
      _error = null;
      _extractedText = null;
    });

    try {
      final response = await _runLocalOcr(image);
      if (!mounted) return;

      if (!response.hasText || response.extractedText.isEmpty) {
        setState(() {
          _error = 'No readable text found in the image.';
          _loading = false;
        });
      } else {
        await _db.insertHistoryIfEnabled(
          type: 'read',
          result: response.extractedText,
        );
        if (!mounted) return;
        setState(() {
          _extractedText = response.extractedText;
          _loading = false;
        });
        // Automatically speak the extracted text
        await TtsService.instance.speak(response.extractedText);
      }
    } catch (e) {
      debugPrint('ReadScreen OCR error: $e');
      if (!mounted) return;
      setState(() {
        _error = 'Text recognition failed. Please try again.';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final imageFile = _validatedImage?.file;

    return Scaffold(
      appBar: AppBar(title: const Text('Read')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                label:
                    'Text reading feature. Take a photo of text to have it read aloud.',
                child: Text(
                  'Point the camera at any text — signs, menus, labels — and extract it offline (Latin script supported).',
                  style: Theme.of(context).textTheme.bodyLarge,
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 24),
              if (imageFile != null) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.file(imageFile, height: 220, fit: BoxFit.cover),
                ),
                const SizedBox(height: 16),
              ],
              Semantics(
                button: true,
                label: 'Choose image source',
                child: ElevatedButton.icon(
                  onPressed: _loading
                      ? null
                      : () async {
                          final source = await showImageSourceDialog(context);
                          if (source != null) await _pickImage(source);
                        },
                  icon: const Icon(Icons.add_a_photo),
                  label: Text(imageFile == null ? 'Select Image' : 'Change Image'),
                ),
              ),
              const SizedBox(height: 12),
              Semantics(
                button: true,
                label: 'Extract and read text from the image',
                child: ElevatedButton.icon(
                  onPressed: (imageFile != null && !_loading) ? _recognizeText : null,
                  icon: _loading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.text_fields),
                  label: Text(_loading ? 'Reading…' : 'Read Text'),
                ),
              ),
              const SizedBox(height: 24),
              if (_extractedText != null)
                ResultCard(text: _extractedText!, type: 'read'),
              if (_extractedText != null) ...[
                const SizedBox(height: 12),
                Semantics(
                  button: true,
                  label: 'Speak the extracted text aloud',
                  child: OutlinedButton.icon(
                    onPressed: () => TtsService.instance.speak(_extractedText!),
                    icon: const Icon(Icons.volume_up),
                    label: const Text('Speak'),
                  ),
                ),
                const SizedBox(height: 8),
                Semantics(
                  button: true,
                  label: 'Stop speaking',
                  child: OutlinedButton.icon(
                    onPressed: () => TtsService.instance.stop(),
                    icon: const Icon(Icons.stop),
                    label: const Text('Stop'),
                  ),
                ),
              ],
              if (_error != null) ResultCard(text: _error!, type: 'error'),
            ],
          ),
        ),
      ),
    );
  }
}
