import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:physical_treatment_and_health_support_system/core/themes/design_tokens.dart';
import 'package:physical_treatment_and_health_support_system/model/entity/personalised_review.dart';

class PersonalisedReviewPanel extends StatelessWidget {
  const PersonalisedReviewPanel({
    super.key,
    required this.request,
    required this.onRetry,
    required this.fallback,
    this.onReviewPlan,
    this.onSelectDay,
    this.needsSecureServer = false,
  });

  final Future<PersonalisedReview?>? request;
  final VoidCallback onRetry;
  final Widget fallback;
  final ValueChanged<DateTime>? onReviewPlan;
  final ValueChanged<DateTime>? onSelectDay;
  final bool needsSecureServer;

  @override
  Widget build(BuildContext context) => FutureBuilder<PersonalisedReview?>(
    future: request,
    key: ObjectKey(request),
    builder: (context, snapshot) {
      final review = snapshot.data;
      final loading = request != null && snapshot.connectionState != ConnectionState.done;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
            Text(
              review?.usesAi == true ? 'AI suggested next steps' : 'Weekly AI review',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                color: AppTokens.brandDeep, fontWeight: FontWeight.w700,
              ),
            ),
          const SizedBox(height: 8),
          if (loading) ...[
            const LinearProgressIndicator(semanticsLabel: 'Reviewing your records'),
            const SizedBox(height: 8),
            const Text('Reviewing your records…'),
          ] else if (review == null) ...[
            Text(needsSecureServer
                ? 'AI review is unavailable on this connection. Showing the built-in guidance.'
                : 'No AI result was received for this week. Showing the built-in guidance.'),
            if (!needsSecureServer && request != null)
              TextButton(onPressed: onRetry, child: const Text('Retry AI review')),
          ] else if (review.usesAi)
            const Text('AI reviewed the findings for this week. Its selected next steps are shown below.')
          else
            Text(switch (review.aiStatus) {
              'low_confidence' => 'The AI confidence check was too low. Showing the built-in guidance.',
              'safety' => 'This safety guidance is shown immediately and takes priority over AI suggestions.',
              'no_action' => 'The available records do not support an action for AI to review this week.',
              'unavailable' => 'The AI service did not return a usable result. Showing the built-in guidance.',
              _ => 'This report uses built-in guidance.',
            }),
          if (review == null)
            fallback
          else ...[
            _ReviewContent(review: review, onRetry: onRetry, onReviewPlan: onReviewPlan, onSelectDay: onSelectDay),
            if (review.insights.isEmpty && review.warning == null) fallback,
          ],
        ],
      );
    },
  );
}

class _ReviewContent extends StatelessWidget {
  const _ReviewContent({required this.review, required this.onRetry, this.onReviewPlan, this.onSelectDay});

  final PersonalisedReview review;
  final VoidCallback onRetry;
  final ValueChanged<DateTime>? onReviewPlan;
  final ValueChanged<DateTime>? onSelectDay;

  @override
  Widget build(BuildContext context) {
    final date = DateFormat('d MMM yyyy');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${date.format(review.start)} – ${date.format(review.end)} · '
          'Reviewed ${DateFormat('d MMM, HH:mm').format(review.generatedAt)}',
          style: const TextStyle(color: AppTokens.inkMuted),
        ),
        if (review.warning case final warning?)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: AppTokens.dangerContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(warning, style: const TextStyle(
              color: AppTokens.onDanger,
              fontWeight: FontWeight.w700,
            )),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(review.summary),
        ),
        if (review.sufficiency != 'sufficient')
          Text(
            review.sufficiency == 'insufficient'
                ? 'More records needed'
                : 'Based on the records available',
            style: const TextStyle(color: AppTokens.inkMuted, fontWeight: FontWeight.w600),
          ),
        for (final (index, insight) in review.insights.indexed)
          _InsightCard(insight, key: PageStorageKey(
            ('review-insight', review.start, review.end, index, insight.title),
          )),
        if (review.progress.isNotEmpty)
          ExpansionTile(
            key: PageStorageKey(('review-progress', review.start, review.end)),
            tilePadding: EdgeInsets.zero,
            title: const Text('Progress to keep up'),
            children: [for (final item in review.progress) _line(item)],
          ),
        if (review.projection case final projection?)
          _Projection(projection, onReviewPlan: onReviewPlan, onSelectDay: onSelectDay),
        if (review.missing.isNotEmpty)
          ExpansionTile(
            key: PageStorageKey(('review-missing', review.start, review.end)),
            tilePadding: EdgeInsets.zero,
            title: const Text('What information is missing'),
            children: [for (final item in review.missing) _line(item)],
          ),
        if (!review.usesAi && review.warning == null && review.insights.isNotEmpty &&
            review.aiStatus != 'safety' && review.aiStatus != 'no_action')
          TextButton(onPressed: onRetry, child: const Text('Retry AI review')),
      ],
    );
  }
}

class _InsightCard extends StatelessWidget {
  const _InsightCard(this.insight, {super.key});
  final PersonalInsight insight;

  @override
  Widget build(BuildContext context) {
    final (label, tone, fill) = switch (insight.priority) {
      InsightPriority.urgent => ('Urgent', AppTokens.onDanger, AppTokens.dangerContainer),
      InsightPriority.high => ('High priority', AppTokens.onWarn, AppTokens.warnContainer),
      InsightPriority.medium => ('Medium priority', AppTokens.brandDeep, AppTokens.tint),
      InsightPriority.low => ('Low priority', AppTokens.inkMuted, AppTokens.screenBackground),
    };
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: AppTokens.cardBorder),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(8)),
                child: Text(label, style: TextStyle(color: tone, fontWeight: FontWeight.w700)),
              ),
              Text(insight.timeframe, style: const TextStyle(color: AppTokens.inkMuted)),
            ],
          ),
          const SizedBox(height: 8),
          Text(insight.title, style: Theme.of(context).textTheme.titleMedium),
          _line(insight.situation),
          _section('How to do it', insight.actions.firstOrNull ?? ''),
          for (final action in insight.actions.skip(1)) _line(action),
          _section('Why it matters', insight.reason),
          _section('Potential benefit', insight.benefit),
          _section('How to monitor', insight.monitoring),
          if (insight.professionalReview)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('Discuss this with your care team', style: TextStyle(
                fontWeight: FontWeight.w700,
              )),
            ),
          if (insight.evidence.isNotEmpty || insight.precautions.isNotEmpty)
            ExpansionTile(
              key: const PageStorageKey('supporting-records'),
              tilePadding: EdgeInsets.zero,
              title: const Text('Supporting records and precautions'),
              children: [
                for (final evidence in insight.evidence)
                  _line('${evidence.metric}: ${evidence.value} ${evidence.unit}'
                      '${evidence.target == null ? '' : ' (target ${_number(evidence.target)} ${evidence.unit})'}'
                      '\n${evidence.source}'),
                for (final precaution in insight.precautions) _line(precaution),
              ],
            ),
        ],
      ),
    );
  }
}

class _Projection extends StatelessWidget {
  const _Projection(this.projection, {this.onReviewPlan, this.onSelectDay});

  final DailyNutritionProjection projection;
  final ValueChanged<DateTime>? onReviewPlan;
  final ValueChanged<DateTime>? onSelectDay;

  @override
  Widget build(BuildContext context) => ExpansionTile(
    key: PageStorageKey(('nutrition-projection', projection.day)),
    tilePadding: EdgeInsets.zero,
    initiallyExpanded: true,
    title: Text('Daily nutrition projection · ${DateFormat('d MMM').format(projection.day)}'),
    subtitle: const Text('Estimated nutrients from food already logged plus meals still planned for this day.'),
    expandedCrossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (onSelectDay != null)
        TextButton.icon(
          onPressed: () => onSelectDay!(projection.day),
          icon: const Icon(Icons.calendar_today_outlined),
          label: const Text('Choose a projection day'),
        ),
      for (final note in projection.notes) _line(note),
      _foods('Already logged', projection.logged),
      _foods('Upcoming planned meals', projection.planned),
      Text(
        projection.nutrients.any((row) => row.projected != null)
            ? 'Projected daily intake'
            : 'Daily nutrient summary',
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      if (!projection.nutrients.any((row) => row.projected != null))
        _line('There is no full-day estimate for this date.'),
      const SizedBox(height: 4),
      for (final row in projection.nutrients.where((row) =>
          row.logged != null || row.planned != null || row.projected != null || row.target != null))
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(row.metric, style: const TextStyle(fontWeight: FontWeight.w600)),
              if (row.logged != null || row.planned != null)
                Text([
                  if (row.logged != null) 'Logged ${_amount(row.logged, row.unit)}',
                  if (row.planned != null) 'Remaining plan ${_amount(row.planned, row.unit)}',
                ].join(' · ')),
              if (row.projected != null)
                Text('Projected ${_amount(row.projected, row.unit)}'),
              if (row.target != null)
                Text('${switch (row.targetKind) {
                  'maximum' => 'Daily limit',
                  'minimum' => 'Daily minimum',
                  _ => 'Daily reference',
                }} ${_amount(row.target, row.unit)}'),
              if (row.remainingTarget case final remaining?)
                Text(_difference('Based on logs', remaining, row)),
              if (row.gap case final gap?)
                Text(_difference('After planned meals', gap, row)),
            ],
          ),
        ),
      if (onReviewPlan != null && projection.planned.isNotEmpty)
        OutlinedButton(
          onPressed: () => onReviewPlan!(projection.day),
          child: const Text('Review meals in your diet plan'),
        ),
    ],
  );

  Widget _foods(String title, List<ProjectedFood> foods) => ExpansionTile(
    key: PageStorageKey(('projection-foods', title)),
    tilePadding: EdgeInsets.zero,
    title: Text(title),
    children: [
      if (foods.isEmpty) _line('No entries available.'),
      for (final food in foods)
        _line('${_slot(food.slot)} · ${food.name} · ${_number(food.grams)} g'
            '${food.estimated ? ' (estimated)' : ''}\n${food.source}'),
    ],
  );

  String _difference(String prefix, double value, ProjectedNutrient row) {
    if (value == 0) return '$prefix: at the daily figure';
    final position = value < 0 ? 'over' : 'below';
    final quantity = _amount(value.abs(), row.unit);
    return '$prefix: $quantity $position';
  }

  String _slot(String code) => code.isEmpty
      ? 'Meal'
      : '${code[0].toUpperCase()}${code.substring(1).toLowerCase()}';
}

Widget _section(String title, String value) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    const SizedBox(height: 8),
    Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
    _line(value),
  ],
);

Widget _line(String value) => Align(
  alignment: Alignment.centerLeft,
  child: Padding(
    padding: const EdgeInsets.only(top: 4, bottom: 4),
    child: Text(value, style: const TextStyle(height: 1.4)),
  ),
);

String _number(double? value) =>
    value == null ? '—' : value.toStringAsFixed(value % 1 == 0 ? 0 : 1);

String _amount(double? value, String unit) =>
    value == null ? 'Unavailable' : '${_number(value)} $unit';
