import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:et_smartglass/features/navigation/services/route_readiness_probe.dart';

class RouteReadinessScreen extends StatefulWidget {
  final Uri endpoint;
  final Future<RouteReadinessResult> Function(CancelToken)? check;

  const RouteReadinessScreen({super.key, required this.endpoint, this.check});

  @override
  State<RouteReadinessScreen> createState() => _RouteReadinessScreenState();
}

class _RouteReadinessScreenState extends State<RouteReadinessScreen> {
  late final _probe = widget.check == null
      ? RouteReadinessProbe(widget.endpoint)
      : null;
  bool _optedIn = false;
  CancelToken? _request;
  RouteReadinessResult? _result;
  String? _message;

  Future<void> _run() async {
    if (!_optedIn || _request != null) return;
    final token = CancelToken();
    setState(() {
      _request = token;
      _optedIn = false;
      _result = null;
      _message = 'Checking a sample walking route…';
    });
    try {
      final result =
          await (widget.check?.call(token) ?? _probe!.run(cancel: token));
      if (!mounted || !identical(_request, token)) return;
      setState(() {
        _result = result;
        _message = 'The provider returned a usable sample route.';
      });
    } on Exception {
      if (mounted && identical(_request, token)) {
        setState(
          () => _message =
              'The sample check failed. Verify the provider, HTTPS and local routing coverage.',
        );
      }
    } on ArgumentError {
      if (mounted && identical(_request, token)) {
        setState(
          () => _message = 'The provider returned invalid route geometry.',
        );
      }
    } finally {
      if (mounted && identical(_request, token)) {
        setState(() => _request = null);
      }
    }
  }

  void _cancel() {
    _request?.cancel();
    setState(() {
      _request = null;
      _message = 'Sample check canceled.';
    });
  }

  @override
  void dispose() {
    _request?.cancel();
    _probe?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final start = RouteReadinessProbe.sampleStart;
    final finish = RouteReadinessProbe.sampleFinish;
    final result = _result;
    return Scaffold(
      appBar: AppBar(title: const Text('Walking provider check')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('Provider ${widget.endpoint.host}'),
            Text('Sample start ${start.latitude}, ${start.longitude}'),
            Text('Sample destination ${finish.latitude}, ${finish.longitude}'),
            const Text(
              'The sample uses fixed map points in Addis Ababa. No phone location is requested.',
            ),
            CheckboxListTile(
              title: const Text(
                'Send these sample coordinates to this provider',
              ),
              value: _optedIn,
              onChanged: _request != null
                  ? null
                  : (checked) => setState(() => _optedIn = checked == true),
            ),
            ElevatedButton(
              onPressed: _optedIn && _request == null ? _run : null,
              child: const Text('Check sample walking route'),
            ),
            if (_request != null)
              TextButton(
                onPressed: _cancel,
                child: const Text('Cancel sample check'),
              ),
            if (_message case final message?)
              Semantics(liveRegion: true, child: Text(message)),
            if (result != null) ...[
              Text('Walking steps ${result.stepCount}'),
              Text('Elapsed time ${result.elapsed.inMilliseconds} ms'),
              Text('Request body ${result.requestBytes} bytes'),
              Text('Response body ${result.responseBytes} bytes'),
            ],
          ],
        ),
      ),
    );
  }
}
