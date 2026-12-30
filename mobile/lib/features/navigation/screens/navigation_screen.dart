import 'package:material_ui/material_ui.dart';
import 'package:et_smartglass/features/navigation/services/place_search.dart';
import 'package:et_smartglass/features/navigation/services/valhalla_pedestrian_routes.dart';
import 'package:et_smartglass/features/navigation/services/walking_navigation_controller.dart';
import 'package:et_smartglass/features/navigation/services/walking_navigation_ports.dart';
import 'package:et_smartglass/features/navigation/widgets/place_search_panel.dart';
import 'package:et_smartglass/features/voice/services/speech_input_service.dart';
import 'package:et_smartglass/features/voice/services/voice_feedback_service.dart';

class NavigationScreen extends StatefulWidget {
  final WalkingNavigationController Function()? createController;
  final PlaceSearchSource? placeSearch;
  final ManagedVoiceInput? voiceInput;
  final VoiceFeedbackService? voice;
  final String? initialPlace;
  final VoidCallback? configure;

  const NavigationScreen({
    super.key,
    this.createController,
    this.placeSearch,
    this.voiceInput,
    this.voice,
    this.initialPlace,
    this.configure,
  });

  @override
  State<NavigationScreen> createState() => _NavigationScreenState();
}

class _NavigationScreenState extends State<NavigationScreen>
    with WidgetsBindingObserver {
  final _latitude = TextEditingController();
  final _longitude = TextEditingController();
  late final _navigation = widget.createController?.call();
  String? _coordinateError;
  bool _confirming = false;
  GeoPoint? _lastDestination;
  String? _lastLabel;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        _navigation?.setForeground(true);
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        _navigation?.setForeground(false);
      case AppLifecycleState.inactive:
        break; // Android permission dialogs can briefly make Flutter inactive.
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _navigation?.dispose();
    _latitude.dispose();
    _longitude.dispose();
    super.dispose();
  }

  Future<void> _coordinates() async {
    final latitude = double.tryParse(_latitude.text.trim());
    final longitude = double.tryParse(_longitude.text.trim());
    GeoPoint destination;
    try {
      if (latitude == null || longitude == null) throw ArgumentError();
      destination = GeoPoint(latitude, longitude);
    } on ArgumentError {
      setState(
        () => _coordinateError =
            'Enter latitude from −90 to 90 and longitude from −180 to 180.',
      );
      return;
    }
    await _confirm(destination);
  }

  Future<void> _confirm(GeoPoint destination, [String? label]) async {
    final navigation = _navigation;
    if (navigation == null || _confirming) return;
    _confirming = true;
    var automaticRerouting = false;
    final routes = navigation.routes;
    final provider = routes is ValhallaPedestrianRoutes
        ? routes.endpoint.host
        : 'the configured walking route provider';
    bool? confirmed;
    try {
      confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => StatefulBuilder(
          builder: (context, update) => AlertDialog(
            title: const Text('Confirm walking destination'),
            scrollable: true,
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  [
                    ?label,
                    '${destination.latitude}, ${destination.longitude}',
                    'Your current location and destination will be sent to $provider.',
                  ].join('\n\n'),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Automatically recalculate this trip'),
                  subtitle: const Text(
                    'If you stay off route, send your updated location and confirmed destination to the routing provider.',
                  ),
                  value: automaticRerouting,
                  onChanged: (checked) =>
                      update(() => automaticRerouting = checked == true),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Confirm and start'),
              ),
            ],
          ),
        ),
      );
    } finally {
      _confirming = false;
    }
    if (!mounted || confirmed != true) return;
    setState(() {
      _coordinateError = null;
      _lastDestination = destination;
      _lastLabel = label;
    });
    await navigation.start(destination, automaticRerouting: automaticRerouting);
  }

  Widget _body(WalkingNavigationController? navigation) {
    final busy =
        navigation?.status == WalkingStatus.acquiring ||
        navigation?.status == WalkingStatus.routing;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (navigation != null && navigation.status != WalkingStatus.idle) ...[
          if (_lastLabel case final label?)
            Text(label, style: Theme.of(context).textTheme.titleMedium),
          Semantics(
            liveRegion: navigation.instruction == null,
            child: Text(
              navigation.instruction ?? navigation.message,
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          if (navigation.instruction != null && widget.voice != null)
            OutlinedButton.icon(
              onPressed: navigation.repeatDirection,
              icon: const Icon(Icons.volume_up_outlined),
              label: const Text('Repeat direction'),
            ),
          if (_lastDestination case final destination?)
            if (navigation.status == WalkingStatus.paused ||
                navigation.status == WalkingStatus.noRoute ||
                navigation.status == WalkingStatus.rerouteUnavailable)
              OutlinedButton(
                onPressed: () => _confirm(destination, _lastLabel),
                child: const Text('Request a new walking route'),
              ),
          OutlinedButton(
            onPressed: navigation.stop,
            child: const Text('Stop guidance'),
          ),
          const SizedBox(height: 16),
        ],
        if (widget.configure != null &&
            (navigation == null ||
                (navigation.status == WalkingStatus.idle &&
                    widget.placeSearch == null)))
          OutlinedButton(
            onPressed: widget.configure,
            child: const Text('Configure walking and place search'),
          ),
        PlaceSearchPanel(
          key: ValueKey(widget.placeSearch),
          initialQuery: widget.initialPlace,
          source: widget.placeSearch,
          voiceInput: widget.voiceInput,
          voice: widget.voice,
          onChoose: navigation == null || busy
              ? null
              : (place) => _confirm(place.point, place.name),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _latitude,
          decoration: const InputDecoration(labelText: 'Destination latitude'),
          keyboardType: const TextInputType.numberWithOptions(
            decimal: true,
            signed: true,
          ),
        ),
        TextField(
          controller: _longitude,
          decoration: const InputDecoration(labelText: 'Destination longitude'),
          keyboardType: const TextInputType.numberWithOptions(
            decimal: true,
            signed: true,
          ),
        ),
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: navigation == null || busy ? null : _coordinates,
          child: const Text('Start walking guidance'),
        ),
        if (_coordinateError case final error?) ...[
          const SizedBox(height: 16),
          Semantics(liveRegion: true, child: Text(error)),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final navigation = _navigation;
    return Scaffold(
      appBar: AppBar(title: const Text('Navigate')),
      body: SafeArea(
        child: navigation == null
            ? _body(null)
            : ListenableBuilder(
                listenable: navigation,
                builder: (context, _) => _body(navigation),
              ),
      ),
    );
  }
}
