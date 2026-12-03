import 'package:flutter/material.dart';
import 'package:physical_treatment_and_health_support_system/core/themes/design_tokens.dart';

class SuggestedNextSteps<T extends Object> extends StatelessWidget {
  const SuggestedNextSteps({
    super.key,
    this.request,
    required this.fallback,
    required this.buildAccepted,
  });

  final Future<T?>? request;
  final Widget fallback;
  final Widget Function(T) buildAccepted;

  @override
  Widget build(BuildContext context) => FutureBuilder<T?>(
    key: ObjectKey(request),
    future: request,
    builder: (_, snapshot) {
      final result = snapshot.data;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            result == null ? 'Suggested next steps' : 'AI suggested next steps',
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: AppTokens.brandDeep,
            ),
          ),
          const SizedBox(height: 4),
          result == null ? fallback : buildAccepted(result),
        ],
      );
    },
  );

  static Widget steps({
    Future<List<String>?>? request,
    required String fallback,
  }) => SuggestedNextSteps<List<String>>(
    request: request,
    fallback: Text(fallback, style: const TextStyle(height: 1.5)),
    buildAccepted: (steps) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (index, step) in steps.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              '${index + 1}. $step',
              style: const TextStyle(height: 1.5),
            ),
          ),
      ],
    ),
  );
}
