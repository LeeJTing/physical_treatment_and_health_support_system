import 'package:flutter/material.dart';
import 'package:physical_treatment_and_health_support_system/core/themes/design_tokens.dart';
import 'package:physical_treatment_and_health_support_system/model/entity/report_explanation.dart';
import 'package:physical_treatment_and_health_support_system/view/common/suggested_next_steps.dart';

class ReportExplanationBody extends StatelessWidget {
  final ReportExplanation explanation;
  final Future<List<String>?>? nextSteps;
  final bool automaticGuidance;
  final Widget? suggestion;
  const ReportExplanationBody(
    this.explanation, {
    super.key,
    this.nextSteps,
    this.automaticGuidance = false,
    this.suggestion,
  });

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final entry in [
        ('Conclusion', explanation.conclusion),
        ('Analysis', explanation.analysis),
        if (suggestion == null && !automaticGuidance)
          ('Suggested next step', explanation.suggestion),
      ]) ...[
        Text(
          entry.$1,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            color: AppTokens.brandDeep,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          entry.$2,
          style: const TextStyle(height: 1.5, color: AppTokens.ink),
        ),
        const SizedBox(height: 12),
      ],
      if (suggestion case final custom?)
        custom
      else if (automaticGuidance) ...[
        SuggestedNextSteps.steps(
          request: nextSteps,
          fallback: explanation.suggestion,
        ),
        const SizedBox(height: 12),
      ],
      for (final action in explanation.actions)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                action.title,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  color: AppTokens.ink,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                action.detail,
                style: const TextStyle(height: 1.5, color: AppTokens.ink),
              ),
            ],
          ),
        ),
    ],
  );
}
