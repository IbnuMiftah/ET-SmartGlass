import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:et_smartglass/core/services/database_service.dart';
import 'package:et_smartglass/core/utils/image_utils.dart';
import 'package:et_smartglass/widgets/image_source_dialog.dart';
import 'package:et_smartglass/widgets/result_card.dart';

class ReadScreen extends StatefulWidget {
  const ReadScreen({super.key});

  @override
  State<ReadScreen> createState() => _ReadScreenState();
}

class _ReadScreenState extends State<ReadScreen> {
  File? _image;
  String? _extractedText;
  String? _error;
  bool _loading = false;

  final TextRecognizer _recognizer = TextRecognizer(script: TextRecognitionScript.latin);

  @override
  void dispose() {
    _recognizer.close();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    final file = source == ImageSource.camera
        ? await ImageUtils.pickFromCamera()
        : await ImageUtils.pickFromGallery();
    if (file == null) return;
    setState(() { _image = file; _extractedText = null; _error = null; });
  }

  Future<void> _recognizeText() async {
    if (_image == null) return;
    setState(() { _loading = true; _error = null; _extractedText = null; });

    try {
      final inputImage = InputImage.fromFile(_image!);
      final RecognizedText recognized = await _recognizer.processImage(inputImage);
      final text = recognized.text.trim();
      if (text.isEmpty) {
        setState(() => _error = 'No readable text found in the image.');
      } else {
        setState(() => _extractedText = text);
        await DatabaseService.instance.insertHistory(
          type: 'read', result: text, imagePath: _image!.path,
        );
      }
    } catch (e) {
      setState(() => _error = 'Text recognition failed. Please try again.');
    } finally {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Read')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              label: 'Text reading feature. Take a photo of text to have it read aloud.',
              child: Text(
                'Point the camera at any text — signs, menus, labels — and extract it.',
                style: Theme.of(context).textTheme.bodyLarge,
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 24),
            if (_image != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.file(_image!, height: 220, fit: BoxFit.cover),
              ),
              const SizedBox(height: 16),
            ],
            Semantics(
              button: true,
              label: 'Choose image source',
              child: ElevatedButton.icon(
                onPressed: () async {
                  final source = await showImageSourceDialog(context);
                  if (source != null) _pickImage(source);
                },
                icon: const Icon(Icons.add_a_photo),
                label: Text(_image == null ? 'Select Image' : 'Change Image'),
              ),
            ),
            const SizedBox(height: 12),
            Semantics(
              button: true,
              label: 'Extract and read text from the image',
              child: ElevatedButton.icon(
                onPressed: (_image != null && !_loading) ? _recognizeText : null,
                icon: _loading
                    ? const SizedBox(width: 20, height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.text_fields),
                label: Text(_loading ? 'Reading…' : 'Read Text'),
              ),
            ),
            const SizedBox(height: 24),
            if (_extractedText != null) ResultCard(text: _extractedText!, type: 'read'),
            if (_error != null) ResultCard(text: _error!, type: 'error'),
          ],
        ),
      ),
    );
  }
}
