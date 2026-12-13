import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:et_smartglass/core/services/api_service.dart';
import 'package:et_smartglass/core/services/database_service.dart';
import 'package:et_smartglass/core/utils/image_utils.dart';
import 'package:et_smartglass/widgets/image_source_dialog.dart';
import 'package:et_smartglass/widgets/result_card.dart';

class DescribeScreen extends StatefulWidget {
  const DescribeScreen({super.key});

  @override
  State<DescribeScreen> createState() => _DescribeScreenState();
}

class _DescribeScreenState extends State<DescribeScreen> {
  File? _image;
  String? _result;
  String? _error;
  bool _loading = false;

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

  Future<void> _describe() async {
    if (_image == null) return;
    setState(() { _loading = true; _error = null; _result = null; });

    final result = await ApiService.instance.describe(_image!);
    if (result.isSuccess) {
      setState(() => _result = result.data);
      await DatabaseService.instance.insertHistory(
        type: 'describe', result: result.data!, imagePath: _image!.path,
      );
    } else {
      setState(() => _error = result.error);
    }
    setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Describe')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              label: 'Scene description feature. Take or select a photo to describe your surroundings.',
              child: Text(
                'Point the camera at your surroundings and get an AI description.',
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
              label: 'Describe the selected image',
              child: ElevatedButton.icon(
                onPressed: (_image != null && !_loading) ? _describe : null,
                icon: _loading
                    ? const SizedBox(width: 20, height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.visibility),
                label: Text(_loading ? 'Describing…' : 'Describe'),
              ),
            ),
            const SizedBox(height: 24),
            if (_result != null) ResultCard(text: _result!, type: 'describe'),
            if (_error != null) ResultCard(text: _error!, type: 'error'),
          ],
        ),
      ),
    );
  }
}
