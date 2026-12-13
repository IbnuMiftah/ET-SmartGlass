import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:et_smartglass/core/services/api_service.dart';
import 'package:et_smartglass/core/services/database_service.dart';
import 'package:et_smartglass/core/utils/image_utils.dart';
import 'package:et_smartglass/widgets/image_source_dialog.dart';
import 'package:et_smartglass/widgets/result_card.dart';

class AskScreen extends StatefulWidget {
  const AskScreen({super.key});

  @override
  State<AskScreen> createState() => _AskScreenState();
}

class _AskScreenState extends State<AskScreen> {
  File? _image;
  String? _result;
  String? _error;
  bool _loading = false;
  final TextEditingController _questionController = TextEditingController();

  @override
  void dispose() {
    _questionController.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    final file = source == ImageSource.camera
        ? await ImageUtils.pickFromCamera()
        : await ImageUtils.pickFromGallery();
    if (file == null) return;

    final withinLimit = await ImageUtils.isWithinSizeLimit(file);
    if (!withinLimit) {
      setState(() => _error = 'Image is too large. Please choose a smaller one.');
      return;
    }
    setState(() { _image = file; _result = null; _error = null; });
  }

  Future<void> _ask() async {
    final question = _questionController.text.trim();
    if (_image == null || question.isEmpty) return;
    setState(() { _loading = true; _error = null; _result = null; });

    final result = await ApiService.instance.ask(_image!, question);
    if (result.isSuccess) {
      setState(() => _result = result.data);
      await DatabaseService.instance.insertHistory(
        type: 'ask', input: question, result: result.data!, imagePath: _image!.path,
      );
    } else {
      setState(() => _error = result.error);
    }
    setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ask')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              label: 'Ask a question about what the camera sees.',
              child: Text(
                'Select an image, type or speak your question, then tap Ask.',
                style: Theme.of(context).textTheme.bodyLarge,
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 24),
            if (_image != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.file(_image!, height: 200, fit: BoxFit.cover),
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
            const SizedBox(height: 20),
            Semantics(
              label: 'Question text field',
              hint: 'Type your question about the image here',
              child: TextField(
                controller: _questionController,
                style: const TextStyle(fontSize: 18),
                decoration: const InputDecoration(
                  labelText: 'Your Question',
                  hintText: 'e.g. What colour is the door?',
                  border: OutlineInputBorder(),
                  contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                ),
                maxLines: 2,
                textInputAction: TextInputAction.done,
              ),
            ),
            const SizedBox(height: 16),
            Semantics(
              button: true,
              label: 'Submit question',
              child: ElevatedButton.icon(
                onPressed: (_image != null &&
                        _questionController.text.trim().isNotEmpty &&
                        !_loading)
                    ? _ask
                    : null,
                icon: _loading
                    ? const SizedBox(width: 20, height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.question_answer),
                label: Text(_loading ? 'Asking…' : 'Ask'),
              ),
            ),
            const SizedBox(height: 24),
            if (_result != null) ResultCard(text: _result!, type: 'ask'),
            if (_error != null) ResultCard(text: _error!, type: 'error'),
          ],
        ),
      ),
    );
  }
}
