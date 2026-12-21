import 'dart:async';

import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:et_smartglass/features/navigation/services/place_search.dart';
import 'package:et_smartglass/features/voice/services/speech_input_service.dart';
import 'package:et_smartglass/features/voice/services/voice_feedback_service.dart';

class PlaceSearchPanel extends StatefulWidget {
  final String? initialQuery;
  final PlaceSearchSource? source;
  final ManagedVoiceInput? voiceInput;
  final VoiceFeedbackService? voice;
  final ValueChanged<WalkingPlace>? onChoose;

  const PlaceSearchPanel({
    super.key,
    this.initialQuery,
    this.source,
    this.voiceInput,
    this.voice,
    this.onChoose,
  });

  @override
  State<PlaceSearchPanel> createState() => _PlaceSearchPanelState();
}

class _PlaceSearchPanelState extends State<PlaceSearchPanel> {
  late final TextEditingController _query;
  late String _lastText;
  CancelToken? _search;
  List<WalkingPlace> _places = const [];
  String? _message;
  bool _consent = false;
  bool _listening = false;
  int _dictationGeneration = 0;

  @override
  void initState() {
    super.initState();
    _query = TextEditingController(text: widget.initialQuery);
    _lastText = _query.text;
    _query.addListener(_edited);
  }

  void _edited() {
    if (_query.text == _lastText) return;
    _lastText = _query.text;
    _search?.cancel();
    setState(() {
      _search = null;
      _places = const [];
      _message = null;
      _consent = false;
    });
  }

  Future<void> _submit() async {
    final source = widget.source;
    final name = _query.text.trim();
    if (source == null || !_consent || name.isEmpty || _search != null) return;
    final token = CancelToken();
    setState(() {
      _search = token;
      _consent = false;
      _places = const [];
      _message = 'Searching for places…';
    });
    try {
      final places = await source.search(name, cancel: token);
      if (!mounted || !identical(_search, token)) return;
      setState(() {
        _places = places;
        _message = places.isEmpty
            ? 'No places matched. Try a more specific place name.'
            : 'Choose a place to confirm the destination.';
      });
    } on PlaceSearchException catch (error) {
      if (mounted && identical(_search, token)) {
        setState(() => _message = error.message);
      }
    } on Exception {
      if (mounted && identical(_search, token)) {
        setState(
          () => _message =
              'Place search is unavailable. Try again or enter coordinates.',
        );
      }
    } finally {
      if (mounted && identical(_search, token)) setState(() => _search = null);
    }
  }

  Future<void> _dictate() async {
    final input = widget.voiceInput;
    if (input == null) return;
    final generation = ++_dictationGeneration;
    if (_listening) {
      await input.cancel();
      if (mounted && generation == _dictationGeneration) {
        setState(() => _listening = false);
      }
      return;
    }
    setState(() => _listening = true);
    try {
      final voice = widget.voice;
      if (voice != null && !await voice.prepareForVoiceInput()) {
        throw const VoiceInputException(
          'Wait for the current alert to finish before dictating.',
        );
      }
      if (!mounted || generation != _dictationGeneration) return;
      final place = await input.listenForQuestion();
      if (mounted &&
          generation == _dictationGeneration &&
          place != null &&
          ModalRoute.of(context)?.isCurrent == true) {
        _query.text = place;
        _query.selection = TextSelection.collapsed(offset: _query.text.length);
      }
    } on VoiceInputException catch (error) {
      if (mounted && generation == _dictationGeneration) {
        setState(() => _message = error.message);
      }
    } finally {
      if (mounted && generation == _dictationGeneration) {
        setState(() => _listening = false);
      }
    }
  }

  @override
  void dispose() {
    _search?.cancel();
    if (_listening) unawaited(widget.voiceInput?.cancel());
    _query.removeListener(_edited);
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final source = widget.source;
    final maySearch = source != null;
    final destination = source is NominatimPlaceSearch
        ? source.endpoint.host
        : null;
    final hasQuery = _query.text.trim().isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _query,
          readOnly: _listening,
          maxLength: NominatimPlaceSearch.maxQueryLength,
          decoration: const InputDecoration(
            labelText: 'Destination place name',
          ),
        ),
        if (widget.voiceInput != null)
          TextButton.icon(
            onPressed: _dictate,
            icon: const Icon(Icons.mic),
            label: Text(_listening ? 'Cancel listening' : 'Dictate place name'),
          ),
        if (maySearch) ...[
          CheckboxListTile(
            title: Text(
              destination == null
                  ? 'Send this place name to the configured search provider'
                  : 'Send this place name to $destination',
            ),
            value: _consent,
            onChanged: _search == null && hasQuery && !_listening
                ? (checked) => setState(() => _consent = checked == true)
                : null,
          ),
          OutlinedButton(
            onPressed: _consent && _search == null && !_listening
                ? _submit
                : null,
            child: const Text('Search for place'),
          ),
          const Text(NominatimPlaceSearch.attribution),
        ] else
          const Text(
            'Configure a place search provider in Device integration, or enter coordinates below.',
          ),
        if (_message case final message?)
          Semantics(liveRegion: true, child: Text(message)),
        for (final place in _places)
          OutlinedButton(
            onPressed: widget.onChoose == null || _listening
                ? null
                : () => widget.onChoose!(place),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(place.name),
                Text('${place.point.latitude}, ${place.point.longitude}'),
              ],
            ),
          ),
      ],
    );
  }
}
