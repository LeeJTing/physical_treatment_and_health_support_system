import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:physical_treatment_and_health_support_system/core/themes/design_tokens.dart';
import 'package:physical_treatment_and_health_support_system/model/business_logic/health_insights_service/health_guidance_service.dart';
import 'package:physical_treatment_and_health_support_system/model/entity/diet_food_guidance.dart';
import 'package:physical_treatment_and_health_support_system/shared_client/api_client/api_client.dart';
import 'package:physical_treatment_and_health_support_system/view/common/suggested_next_steps.dart';

/// Same content is used in Diet review, Health insights and the weekly PDF.
class DietFoodGuidanceBody extends StatelessWidget {
  final DietFoodGuidance guidance;
  final DateTime? selectedDay;
  final GuidanceSession? guidanceSession;
  const DietFoodGuidanceBody(
    this.guidance, {
    super.key,
    this.selectedDay,
    this.guidanceSession,
  });

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Food choices for your next meals',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: AppTokens.ink,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          guidance.basis,
          style: const TextStyle(color: AppTokens.inkMuted, height: 1.4),
        ),
        if (guidanceSession case final session?)
          _DietNextSteps(
            key: ValueKey((guidance, selectedDay)),
            choices: guidance.suggestionsFor(selectedDay),
            selectedDay: selectedDay,
            session: session,
          ),
        const SizedBox(height: 16),
        const Text(
          'Weekly priorities',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppTokens.brandDeep,
          ),
        ),
        if (guidance.priorities.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'No supported food change identified for the recorded week. Check each day’s coverage below.',
            ),
          ),
        for (final p in guidance.priorities)
          _WeeklyFoodCard(p),
        const SizedBox(height: 16),
        const Text(
          'Daily food review',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppTokens.brandDeep,
          ),
        ),
        for (final d in guidance.days.where(
          (d) =>
              selectedDay == null || DateUtils.isSameDay(d.date, selectedDay),
        ))
          ExpansionTile(
            key: PageStorageKey('food-guidance-${d.date.toIso8601String()}'),
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(bottom: 12),
            title: Text(
              DateFormat('EEE, d MMM').format(d.date),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text('${d.actions.length} food options to review'),
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Text(d.conclusion, style: const TextStyle(height: 1.4)),
              ),
              for (final a in d.actions)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(top: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: a.kind == FoodGuidanceKind.replace
                        ? AppTokens.dangerContainer
                        : AppTokens.tint,
                    borderRadius: BorderRadius.circular(AppTokens.radiusField),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        a.label,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: a.kind == FoodGuidanceKind.replace
                              ? AppTokens.onDanger
                              : AppTokens.brandDeep,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        a.portion,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(a.reason, style: const TextStyle(height: 1.4)),
                    ],
                  ),
                ),
            ],
          ),
      ],
    ),
  );
}

class _DietNextSteps extends StatelessWidget {
  const _DietNextSteps({
    super.key,
    required this.choices,
    required this.selectedDay,
    required this.session,
  });

  final List<DietGuidanceChoice> choices;
  final DateTime? selectedDay;
  final GuidanceSession session;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: SuggestedNextSteps<List<DietGuidanceChoice>>(
      request: session.suggestFoods(
        context.read<ApiClient?>(),
        selectedDay,
        choices,
      ),
      fallback: choices.isEmpty
          ? const Text(
              'The meals available for this period do not support a specific food or portion change. Keep the portions and restrictions agreed with your care team.',
            )
          : _foodSteps([
              ...choices.where((choice) => choice.isMore).take(1),
              ...choices.where((choice) => !choice.isMore).take(1),
            ]),
      buildAccepted: _foodSteps,
    ),
  );

  Widget _foodSteps(List<DietGuidanceChoice> selected) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final more in [true, false])
        for (final option in selected.where((choice) => choice.isMore == more))
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  more
                      ? 'What to eat more of'
                      : 'What to eat less of or replace',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                if (option.dates.length > 1)
                  Text(
                    'Example from ${DateFormat('d MMM').format(option.dates.last)}',
                    style: const TextStyle(color: AppTokens.inkMuted),
                  ),
                Text(option.action.portion),
                Text(option.action.reason, style: const TextStyle(height: 1.4)),
                Text(
                  'Evidence: ${option.dates.map((date) => DateFormat('d MMM').format(date)).join(', ')}',
                  style: const TextStyle(color: AppTokens.inkMuted),
                ),
              ],
            ),
          ),
    ],
  );
}

class _WeeklyFoodCard extends StatelessWidget {
  const _WeeklyFoodCard(this.priority);
  final WeeklyFoodPriority priority;

  @override
  Widget build(BuildContext context) {
    final action = priority.example;
    final replace = action.kind == FoodGuidanceKind.replace;
    final date = DateFormat('d MMM');
    final theme = Theme.of(context).textTheme;
    Widget portion(String label, String value) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: theme.labelMedium?.copyWith(color: AppTokens.inkMuted)),
        Text(value, style: theme.titleSmall?.copyWith(color: AppTokens.ink)),
      ],
    );
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: AppTokens.cardBorder),
        borderRadius: BorderRadius.circular(AppTokens.radiusCard),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(action.foodName, style: theme.titleMedium),
          Text('${action.slot.label} · ${date.format(priority.exampleDate)}',
              style: theme.bodySmall?.copyWith(color: AppTokens.inkMuted)),
          const SizedBox(height: 8),
          Text(switch (action.kind) {
            FoodGuidanceKind.reduce => 'Try a smaller portion',
            FoodGuidanceKind.restore => 'Return toward the planned portion',
            FoodGuidanceKind.replace => 'Review this food before eating it again',
          }, style: theme.labelLarge?.copyWith(color: replace ? AppTokens.onDanger : AppTokens.brandDeep)),
          const SizedBox(height: 8),
          Wrap(spacing: 28, runSpacing: 8, children: [
            portion('Recorded', '${FoodGuidanceAction.grams(action.loggedG)} g'),
            portion(replace ? 'Suggested change' : 'Suggested portion', priority.suggestedPortion),
          ]),
          const SizedBox(height: 8),
          Text(action.summary),
          ExpansionTile(
            key: PageStorageKey(('weekly-food-evidence', action.foodKey,
                action.slot, action.kind, priority.exampleDate)),
            tilePadding: EdgeInsets.zero,
            title: Text('Supporting meals', style: theme.labelLarge),
            subtitle: Text(priority.coverage),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            expandedAlignment: Alignment.centerLeft,
            children: [
              if (priority.mealCount > 1) Text('Portion difference: ${priority.weeklyDifference}.'),
              Text(priority.dates.map(date.format).join(' · ')),
            ],
          ),
        ],
      ),
    );
  }
}
