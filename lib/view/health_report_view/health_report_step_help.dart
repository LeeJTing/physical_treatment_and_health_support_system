import 'package:flutter/material.dart';
import 'package:physical_treatment_and_health_support_system/core/themes/design_tokens.dart';
import 'package:physical_treatment_and_health_support_system/model/business_logic/health_insights_service/health_guidance_service.dart';
import 'package:physical_treatment_and_health_support_system/model/entity/report_explanation.dart';
import 'package:physical_treatment_and_health_support_system/shared_client/api_client/api_client.dart';
import 'package:physical_treatment_and_health_support_system/view/common/guidance_request_panel.dart';
import 'package:provider/provider.dart';

class HealthReportStepHelp extends StatelessWidget {
  const HealthReportStepHelp({super.key, required this.topic});

  final ReportGuidanceTopic topic;

  @override
  Widget build(BuildContext context) => GuidanceRequestPanel<List<String>>(
    label: 'Explain this step',
    request: () async {
      final api = context.read<ApiClient?>();
      if (api == null) return null;
      return HealthGuidanceService(api).explain(topic);
    },
    resultBuilder: (steps) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'How to follow this step',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: AppTokens.brandDeep,
          ),
        ),
        for (final (index, step) in steps.indexed)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              '${index + 1}. $step',
              style: const TextStyle(height: 1.5),
            ),
          ),
      ],
    ),
  );
}
