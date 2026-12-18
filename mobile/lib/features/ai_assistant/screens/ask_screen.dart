import 'dart:async';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:et_smartglass/core/constants/app_constants.dart';
import 'package:et_smartglass/core/services/api_service.dart';
import 'package:et_smartglass/core/services/database_service.dart';
import 'package:et_smartglass/core/services/integration_interfaces.dart';
import 'package:et_smartglass/features/camera/services/glasses_capture.dart';
import 'package:et_smartglass/core/utils/image_utils.dart';
import 'package:et_smartglass/widgets/image_source_dialog.dart';
import 'package:et_smartglass/widgets/result_card.dart';

class AskScreen extends StatefulWidget {
  final ApiService? apiService;
  final DatabaseService? databaseService;
  final CameraImageSource? glassesCamera;
  final Future<File?> Function(ImageSource)? imagePicker;

  const AskScreen({
    super.key,
    this.apiService,
    this.databaseService,
    this.glassesCamera,
    this.imagePicker,
  });

  @override
  State<AskScreen> createState() => _AskScreenState();
}

class _AskScreenState extends State<AskScreen> {
  ApiService get _api => widget.apiService ?? ApiService.instance;
  DatabaseService get _db => widget.databaseService ?? DatabaseService.instance;

  ValidatedImageFile? _validatedImage;
  File? _ownedGlassesImage;
  String? _result;
  String? _error;
  bool _loading = false;
  bool _capturingGlasses = false;
  CancelToken? _cancelToken;
  DateTime? _cooldownUntil;
  String? _lastAskedQuestion;
  String? _lastImagePath;
  final TextEditingController _questionController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _questionController.addListener(_onQuestionChanged);
  }

  void _onQuestionChanged() {
    setState(() {});
  }

  @override
  void dispose() {
    unawaited(releaseGlassesImage(widget.glassesCamera, _ownedGlassesImage));
    _cancelToken?.cancel('Screen disposed');
    _questionController.removeListener(_onQuestionChanged);
    _questionController.dispose();
    super.dispose();
  }

  bool get _canSubmit {
    final trimmed = _questionController.text.trim();
    return _validatedImage != null &&
        trimmed.isNotEmpty &&
        trimmed.length <= AppConstants.maxQuestionLength &&
        !_loading;
  }

  Future<void> _pickImage(ImageSource source) async {
    final picker = widget.imagePicker;
    final File? file = picker != null
        ? await picker(source)
        : (source == ImageSource.camera
              ? await ImageUtils.pickFromCamera()
              : await ImageUtils.pickFromGallery());

    await _useImage(file);
  }

  Future<void> _captureGlasses() async {
    final camera = widget.glassesCamera;
    if (camera == null || _capturingGlasses || _loading) return;
    unawaited(releaseGlassesImage(camera, _ownedGlassesImage));
    _ownedGlassesImage = null;
    setState(() {
      _capturingGlasses = true;
      _validatedImage = null;
      _error = null;
      _result = null;
    });
    try {
      final file = await captureGlassesImage(camera, (message) {
        if (mounted) setState(() => _error = message);
      });
      await _useImage(file, fromGlasses: camera);
    } finally {
      if (mounted) setState(() => _capturingGlasses = false);
    }
  }

  Future<void> _useImage(File? file, {CameraImageSource? fromGlasses}) async {
    if (file == null) return;
    if (!mounted) {
      await releaseGlassesImage(fromGlasses, file);
      return;
    }

    final validation = await ImageUtils.validateImageFile(file);
    if (!mounted || !validation.isValid) {
      unawaited(releaseGlassesImage(fromGlasses, file));
      if (!mounted) return;
      setState(() => _error = validation.error);
      return;
    }

    unawaited(releaseGlassesImage(widget.glassesCamera, _ownedGlassesImage));
    _ownedGlassesImage = fromGlasses == null ? null : file;
    setState(() {
      _validatedImage = validation.image;
      _result = null;
      _error = null;
      _cooldownUntil = null;
    });
  }

  Future<void> _ask() async {
    final image = _validatedImage;
    final question = _questionController.text.trim();
    if (image == null || _loading) return;

    if (question.isEmpty) {
      setState(() => _error = 'Please enter a question about the image.');
      return;
    }
    if (question.length > AppConstants.maxQuestionLength) {
      setState(
        () => _error =
            'Your question must be ${AppConstants.maxQuestionLength} characters or fewer.',
      );
      return;
    }

    final now = DateTime.now();
    if (_cooldownUntil != null &&
        now.isBefore(_cooldownUntil!) &&
        _lastAskedQuestion == question &&
        _lastImagePath == image.file.path) {
      final remaining = _cooldownUntil!.difference(now).inSeconds + 1;
      setState(() {
        _error =
            'Please wait ${remaining}s before asking the same question again.';
      });
      return;
    }

    final token = CancelToken();
    _cancelToken = token;

    setState(() {
      _loading = true;
      _error = null;
      _result = null;
    });

    final result = await _api.ask(
      image: image,
      question: question,
      cancelToken: token,
    );

    if (!mounted) return;

    if (result.isSuccess) {
      final answer = result.data!.answer;
      await _db.insertHistoryIfEnabled(
        type: 'ask',
        input: question,
        result: answer,
      );
      if (!mounted) return;
      setState(() {
        _result = answer;
        _loading = false;
        _cancelToken = null;
        _lastAskedQuestion = question;
        _lastImagePath = image.file.path;
        _cooldownUntil = DateTime.now().add(
          const Duration(seconds: AppConstants.duplicateCooldownSeconds),
        );
      });
    } else {
      final retrySeconds = result.retryAfterSeconds;
      setState(() {
        _error = result.error;
        _loading = false;
        _cancelToken = null;
        if (retrySeconds != null && retrySeconds > 0) {
          _cooldownUntil = DateTime.now().add(Duration(seconds: retrySeconds));
        }
      });
    }
  }

  void _cancelRequest() {
    _cancelToken?.cancel('Cancelled by user');
  }

  @override
  Widget build(BuildContext context) {
    final imageFile = _validatedImage?.file;

    return Scaffold(
      appBar: AppBar(title: const Text('Ask')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                label: 'Ask a question about what the camera sees.',
                child: Text(
                  'Select an image, enter your question, then tap Ask.',
                  style: Theme.of(context).textTheme.bodyLarge,
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 24),
              if (imageFile != null) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.file(imageFile, height: 200, fit: BoxFit.cover),
                ),
                const SizedBox(height: 16),
              ],
              Semantics(
                button: true,
                label: 'Choose image source',
                child: ElevatedButton.icon(
                  onPressed: _loading || _capturingGlasses
                      ? null
                      : () async {
                          final source = await showImageSourceDialog(context);
                          if (source != null) await _pickImage(source);
                        },
                  icon: const Icon(Icons.add_a_photo),
                  label: Text(
                    imageFile == null ? 'Select Image' : 'Change Image',
                  ),
                ),
              ),
              if (widget.glassesCamera != null) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _loading || _capturingGlasses
                      ? null
                      : _captureGlasses,
                  icon: const Icon(Icons.camera_alt_outlined),
                  label: Text(
                    _capturingGlasses ? 'Capturing…' : 'Capture from glasses',
                  ),
                ),
              ],
              const SizedBox(height: 20),
              Semantics(
                label: 'Question text field',
                hint:
                    'Type your question about the image here (up to 500 characters)',
                child: TextField(
                  controller: _questionController,
                  enabled: !_loading,
                  maxLength: AppConstants.maxQuestionLength,
                  style: const TextStyle(fontSize: 18),
                  decoration: const InputDecoration(
                    labelText: 'Your Question',
                    hintText: 'e.g. What colour is the door?',
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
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
                  onPressed: _canSubmit ? _ask : null,
                  icon: _loading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.question_answer),
                  label: Text(_loading ? 'Asking…' : 'Ask'),
                ),
              ),
              if (_loading) ...[
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: _cancelRequest,
                  child: const Text('Cancel Request'),
                ),
              ],
              const SizedBox(height: 24),
              if (_result != null) ResultCard(text: _result!, type: 'ask'),
              if (_error != null) ResultCard(text: _error!, type: 'error'),
            ],
          ),
        ),
      ),
    );
  }
}
