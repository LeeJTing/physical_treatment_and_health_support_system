import 'package:flutter/material.dart';

class GuidanceRequestPanel<T extends Object> extends StatefulWidget {
  const GuidanceRequestPanel({
    super.key,
    required this.label,
    required this.request,
    required this.resultBuilder,
  });

  final String label;
  final Future<T?> Function() request;
  final Widget Function(T) resultBuilder;

  @override
  State<GuidanceRequestPanel<T>> createState() =>
      _GuidanceRequestPanelState<T>();
}

class _GuidanceRequestPanelState<T extends Object>
    extends State<GuidanceRequestPanel<T>> {
  bool _loading = false;
  bool _unavailable = false;
  T? _result;

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _unavailable = false;
    });
    final result = await widget.request();
    if (!mounted) return;
    setState(() {
      _result = result;
      _loading = false;
      _unavailable = result == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_result case final result?) return widget.resultBuilder(result);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_loading) ...[
          const LinearProgressIndicator(
            semanticsLabel: 'Preparing explanation',
          ),
          const SizedBox(height: 8),
          const Text('Preparing explanation…'),
        ] else ...[
          if (_unavailable)
            const Text(
              'The explanation is temporarily unavailable. You can follow the steps above.',
            ),
          TextButton.icon(
            onPressed: _load,
            icon: const Icon(Icons.lightbulb_outline),
            label: Text(_unavailable ? 'Try explanation again' : widget.label),
          ),
        ],
      ],
    );
  }
}
