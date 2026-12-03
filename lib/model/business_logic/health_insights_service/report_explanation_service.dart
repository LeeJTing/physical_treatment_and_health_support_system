import 'package:physical_treatment_and_health_support_system/core/constants/app_constants.dart';
import 'package:physical_treatment_and_health_support_system/model/entity/anomaly_event.dart';
import 'package:physical_treatment_and_health_support_system/model/entity/enums.dart';
import 'package:physical_treatment_and_health_support_system/model/entity/forecast.dart';
import 'package:physical_treatment_and_health_support_system/model/entity/health_analysis.dart';
import 'package:physical_treatment_and_health_support_system/model/entity/health_insights.dart';
import 'package:physical_treatment_and_health_support_system/model/entity/plan_comparison.dart';
import 'package:physical_treatment_and_health_support_system/model/entity/report_explanation.dart';

/// Descriptive interpretations of existing calculations. No new clinical
/// thresholds, inferred diagnoses, external uploads or network dependency.
class ReportExplanationService {
  const ReportExplanationService();

  ReportExplanation weekly(HealthInsights d) {
    final compared = d.comparison.compared;
    final changed = compared.where((m) => m.changed).length;
    final partial = d.completeMealDays < d.elapsedDays;
    return ReportExplanation(
      compared.isEmpty
          ? 'There is not enough comparable meal evidence to assess plan follow-through this week.'
          : changed == 0
          ? 'All ${compared.length} comparable meals were close to the saved plan.'
          : '$changed of ${compared.length} comparable meals differed from the saved plan.',
      '${d.loggedDays}/${d.elapsedDays} elapsed days have meal logs and ${d.completeMealDays} have all three main meals. '
      '${d.sessions.length} completed exercise sessions were recorded. '
      '${partial ? 'Incomplete days limit conclusions about total intake.' : 'Main-meal coverage is complete for elapsed days; snacks and portions may still be missing.'} '
      '${d.notices.isEmpty ? '' : 'Some records could not be loaded; read the data notices before interpreting this report. '}'
      '${d.includesDemo && d.demoCount > 0 ? 'Synthetic presentation records are included, so this is a demonstration rather than a personal health conclusion.' : ''}',
      d.foodGuidance?.nextMealSuggestion ??
          (compared.isEmpty
              ? 'The available meals do not support a specific change this week.'
              : 'For your next meal, use the portions from your current suitable plan when serving the food. This gives you a consistent starting point when meals vary from week to week.'),
      guidanceTopic: !d.comparison.plansAvailable
          ? null
          : d.loggedDays == 0 || (partial && compared.isEmpty)
          ? ReportGuidanceTopic.weeklyLogs
          : compared.isEmpty
          ? ReportGuidanceTopic.weeklyComparison
          : changed > 0
          ? ReportGuidanceTopic.weeklyDifferences
          : ReportGuidanceTopic.weeklyRoutine,
    );
  }

  ReportExplanation fact(HealthInsights d, InsightFact f) {
    switch (f.title) {
      case 'Diet plan follow-through':
        final meals = d.comparison.compared;
        final changed = meals.where((m) => m.changed).length;
        return ReportExplanation(
          meals.isEmpty
              ? 'Plan follow-through cannot be assessed from the available records.'
              : changed == 0
              ? 'The comparable meals matched the saved plan closely.'
              : 'Some recorded food choices or portions differed from the saved plan.',
          f.text,
          meals.isEmpty
              ? 'Save a plan before the meal and log what you eat to enable a fair comparison.'
              : changed > 0
              ? d.foodGuidance?.nextMealSuggestion ?? 'Use the portions in your current suitable meal plan as a guide when serving the next similar meal. The recorded differences alone do not establish a need to eat less.'
              : 'Continue checking portions and recording what you actually eat.',
          guidanceTopic: !d.comparison.plansAvailable
              ? null
              : meals.isEmpty
              ? ReportGuidanceTopic.weeklyComparison
              : changed > 0
              ? ReportGuidanceTopic.weeklyDifferences
              : ReportGuidanceTopic.weeklyRoutine,
        );
      case 'Previous period comparison':
        final prior = d.comparison.previousMeals
            .where(
              (m) =>
                  m.comparable &&
                  m.date.isBefore(
                    d.start
                        .subtract(const Duration(days: 7))
                        .add(Duration(days: d.elapsedDays)),
                  ),
            )
            .toList();
        final current = d.comparison.compared;
        final delta = current.isEmpty || prior.isEmpty
            ? null
            : d.comparison.count(MealComparisonStatus.close) / current.length -
                  prior
                          .where((m) => m.status == MealComparisonStatus.close)
                          .length /
                      prior.length;
        return ReportExplanation(
          delta == null
              ? 'A comparison with the previous period is unavailable.'
              : delta.abs() < .000001
              ? 'The close-to-plan share was unchanged.'
              : delta > 0
              ? 'A larger share of comparable meals was close to plan.'
              : 'A smaller share of comparable meals was close to plan.',
          f.text,
          'Compare the supporting meals in both periods and check recording completeness before attributing the change to your habits.',
          guidanceTopic: delta == null
              ? null
              : ReportGuidanceTopic.compareWeeks,
        );
      case 'Recorded nutrition':
        return ReportExplanation(
          d.completeMealDays < d.loggedDays
              ? 'The recorded averages may understate your actual daily intake.'
              : 'These averages describe logged days, rather than the whole week.',
          f.text,
          d.foodGuidance?.nextMealSuggestion ?? 'Use the portions in your current suitable meal plan as a guide when serving the next similar meal. The recorded differences alone do not establish a need to eat less.',
          guidanceTopic: d.completeMealDays < d.elapsedDays
              ? ReportGuidanceTopic.mealLogging
              : ReportGuidanceTopic.nutritionReview,
        );
      case 'Treatment activity':
        return ReportExplanation(
          d.sessions.isEmpty
              ? 'No completed exercise sessions were recorded this week.'
              : 'Exercise activity was recorded, but session counts alone cannot establish recovery.',
          f.text,
          'Follow your assigned exercise schedule and record completed sessions and symptoms. Review difficulties with your care team before increasing exercise.',
          guidanceTopic: ReportGuidanceTopic.exerciseHistory,
        );
      case 'A useful next step':
      case 'Keep the useful habit':
        return ReportExplanation(
          f.title == 'A useful next step'
              ? 'Meal differences give you a specific habit to review.'
              : 'Keep the recording habit that supports useful comparisons.',
          f.text,
          d.foodGuidance?.nextMealSuggestion ?? 'Use the portions in your current suitable meal plan as a guide when serving the next similar meal. The recorded differences alone do not establish a need to eat less.',
          guidanceTopic: f.title == 'A useful next step'
              ? ReportGuidanceTopic.diet
              : ReportGuidanceTopic.mealLogging,
        );
      default:
        return ReportExplanation(
          f.conclusion ??
              'This comparison describes recorded ${f.title.toLowerCase()} in the two periods; measurement conditions and coverage affect its interpretation.',
          f.text,
          'Keep recording under comparable conditions and check the supporting dates and reading sources. Discuss a persistent change with your care team.',
          guidanceTopic: f.title.startsWith('Systolic blood pressure')
              ? ReportGuidanceTopic.bloodPressure
              : f.title.startsWith(MetricType.bloodGlucose.label)
              ? ReportGuidanceTopic.bloodGlucose
              : f.title == MetricType.bodyWeight.label
              ? ReportGuidanceTopic.weight
              : ReportGuidanceTopic.readingHistory,
        );
    }
  }

  ReportExplanation quality(HealthInsights d) {
    final readings = d.readings
        .where(
          (r) =>
              !r.recordedAt.isBefore(d.start) && !r.recordedAt.isAfter(d.asOf),
        )
        .toList();
    final missing = MetricType.values
        .where((m) => !readings.any((r) => r.metricType == m))
        .map((m) => m.label)
        .toList();
    return ReportExplanation(
      readings.isEmpty
          ? 'No valid readings are available for the selected week.'
          : missing.isNotEmpty
          ? 'Some tracked metrics have no readings in the selected week.'
          : 'Each tracked metric has readings; consistency and source still affect interpretation.',
      '${readings.length} valid readings are available in this week. '
          '${missing.isEmpty ? '' : 'No weekly readings for ${missing.join(', ')}. '}'
          '${d.invalidReadings} invalid readings were excluded from the loaded history. '
          '${d.lastSync == null ? 'No successful source sync time is saved.' : 'A saved sync time confirms a source check, not that every watch measurement was imported.'} '
          '${d.notices.isEmpty ? '' : 'Retrieval notices mean the loaded history may be incomplete.'}',
      'If a reading is unexpected, confirm it using your usual reliable device under comparable conditions. That helps distinguish a lasting change from differences in timing or equipment before you change your routine.',
      guidanceTopic: missing.isNotEmpty
          ? ReportGuidanceTopic.readingCoverage
          : ReportGuidanceTopic.readingHistory,
    );
  }

  ReportExplanation recovery(RecoveryProgress p) {
    final checks = [...p.checkIns]..sort((a, b) => a.date.compareTo(b.date));
    if (checks.length < 2) {
      return ReportExplanation(
        'There are too few symptom check-ins to describe a change.',
        '${checks.length} symptom check-ins and ${p.sessions.length} completed sessions are available for this plan. Exercise completion and posture results do not establish symptom recovery.',
        'Follow the exercise level in your assigned plan. If an activity repeatedly feels harder or more painful, discuss that specific movement with your care team before progressing. A single check-in cannot establish that you are ready for more.',
        guidanceTopic: ReportGuidanceTopic.recoveryCheckIns,
      );
    }
    final first = checks.first,
        last = checks.last,
        previous = checks[checks.length - 2];
    final pain = last.pain - first.pain,
        stiffness = last.stiffness - first.stiffness;
    final difficulty = last.difficulty - first.difficulty;
    final worse =
        last.pain > previous.pain ||
        last.stiffness > previous.stiffness ||
        last.difficulty > previous.difficulty;
    String change(int v) => '${v >= 0 ? '+' : ''}$v';
    return ReportExplanation(
      worse
          ? 'At least one symptom score increased since the preceding check-in.'
          : pain <= 0 &&
                stiffness <= 0 &&
                difficulty <= 0 &&
                (pain < 0 || stiffness < 0 || difficulty < 0)
          ? 'Your latest symptom scores are lower or unchanged compared with the first check-in.'
          : pain == 0 && stiffness == 0 && difficulty == 0
          ? 'Your latest symptom scores match the first check-in.'
          : 'Symptom scores show mixed changes compared with the first check-in.',
      '${checks.length} check-ins: pain ${first.pain}/10 to ${last.pain}/10 (${change(pain)} points), stiffness ${first.stiffness}/10 to ${last.stiffness}/10 (${change(stiffness)}), and difficulty ${first.difficulty}/5 to ${last.difficulty}/5 (${change(difficulty)}). Missing days remain unknown; these self-reports do not prove treatment effectiveness.',
      worse
          ? 'Review the increase with your care team before increasing exercise. Note which activities felt difficult in your next check-in.'
          : 'Continue symptom check-ins and follow your assigned exercise plan. Share persistent difficulties with your care team; lower scores alone are not a reason to advance treatment.',
      guidanceTopic: worse
          ? ReportGuidanceTopic.recoveryChanges
          : ReportGuidanceTopic.recoveryCheckIns,
    );
  }

  ReportExplanation health(
    HealthAnalysis? a,
    List<AnomalyEvent> anomalies, {
    bool refreshFailed = false,
  }) {
    final factors = a?.factors() ?? <ScoreFactor>[];
    factors.sort((x, y) => x.subScore.compareTo(y.subScore));
    final focus = a?.healthScore == null ? null : factors.firstOrNull;
    final (suggestion, actions) = _healthActions(
      a,
      anomalies,
      focus,
      refreshFailed: refreshFailed,
    );
    if (a == null) {
      return ReportExplanation(
        'A health conclusion is not available yet.',
        'No saved health analysis is available to interpret.',
        suggestion,
        actions: actions,
      );
    }
    return ReportExplanation(
      a.healthScore == null
          ? 'There is not enough evidence to calculate the Health Score.'
          : 'Your calculated Health Score is ${a.healthScore}/100 (${(a.scoreBand ?? HealthAnalysis.bandFor(a.healthScore!)).label.toLowerCase()}).',
      '${a.summaryText ?? 'The score summarises available readings, meals and recorded exercise.'} '
      '${focus == null ? '' : '${focus.label} has the lowest available factor score (${focus.subScore}/100). ${focus.note} '}'
      '${anomalies.isEmpty ? 'An empty alert list does not establish that all readings are healthy.' : '${anomalies.length} saved alerts appear in the recent history; inspect their dates and explanations.'}',
      suggestion,
      actions: actions,
    );
  }

  (String, List<ReportAction>) _healthActions(
    HealthAnalysis? analysis,
    List<AnomalyEvent> anomalies,
    ScoreFactor? focus, {
    required bool refreshFailed,
  }) {
    final flaggedMetrics = anomalies
        .where((event) => event.isHighSeverity())
        .map((event) => event.metricType.label.toLowerCase())
        .toSet();
    if (flaggedMetrics.isNotEmpty) {
      return (
        'Review the high-severity alerts for ${flaggedMetrics.join(', ')} and follow their advice to consult a health professional.',
        const [
          ReportAction(
            'Find the flagged readings',
            'Open Readings that need attention below. Check the recorded values and dates, then find the matching readings and their sources in Tracking.',
          ),
          ReportAction(
            'Share the context with your care team',
            'Bring the readings, when they were taken, the device you used and any symptoms you noticed. Ask which readings to keep monitoring and when to seek help.',
          ),
        ],
      );
    }
    if (refreshFailed) {
      return (
        'Check your saved records and try refreshing the report again.',
        const [
          ReportAction(
            'Check the latest entries in Tracking',
            'Look for the most recent reading and confirm its date and source. If it is already there, pull down to refresh this report when your connection is available.',
          ),
        ],
      );
    }
    if (analysis?.healthScore == null) {
      final missing = analysis?.missingData ?? const <String>[];
      return (
        missing.isEmpty
            ? 'Check that your recent readings, meals and completed sessions are recorded.'
            : 'The report still needs ${missing.join(' and ')}.',
        const [
          ReportAction(
            'Check readings in Tracking',
            'Save measurements you take as part of your usual care routine. Include the reading time and, for glucose, its timing relative to a meal.',
            guidanceTopic: ReportGuidanceTopic.missingRecords,
          ),
          ReportAction(
            'Fill in missing days as you go',
            'Log what you actually ate and the sessions you completed on their actual dates. Pull down to refresh this report after new records are saved.',
          ),
        ],
      );
    }
    final first = switch (focus?.key) {
      'blood_pressure' => ReportAction(
        'Review blood pressure readings in Tracking',
        _measurementTip(MetricType.bloodPressure),
        guidanceTopic: ReportGuidanceTopic.bloodPressure,
      ),
      'glycaemic' => ReportAction(
        'Check glucose timing in Tracking',
        _measurementTip(MetricType.bloodGlucose),
        guidanceTopic: ReportGuidanceTopic.bloodGlucose,
      ),
      'bmi' => ReportAction(
        'Check your height and weight',
        'Confirm your height in Profile. ${_measurementTip(MetricType.bodyWeight)} Discuss any unexpected weight changes with your care team.',
        guidanceTopic: ReportGuidanceTopic.weight,
      ),
      'activity' => const ReportAction(
        'Review your completed sessions',
        'Check which assigned sessions you completed and use the Recovery diary to record pain, stiffness or difficulty. Discuss recurring difficulties before increasing exercise.',
        guidanceTopic: ReportGuidanceTopic.activity,
      ),
      'diet' => const ReportAction(
        'Review one logged meal',
        'In Diet review, check the foods and portions you logged. If you saved a plan, open Plan comparison to see what differed. Add missing meals or snacks before comparing daily totals.',
        guidanceTopic: ReportGuidanceTopic.diet,
      ),
      _ => const ReportAction(
        'Check the records behind the score',
        'Review your recent reading dates in Tracking and confirm that your meal and completed session logs are up to date.',
        guidanceTopic: ReportGuidanceTopic.scoreRecords,
      ),
    };
    return (
      focus == null
          ? 'Start by reviewing the records used for this score.'
          : 'Start with ${focus.label.toLowerCase()} and check the records behind its score.',
      [
        first,
        const ReportAction(
          'Review the pattern over time',
          'Keep your usual care routine and refresh after adding new records. Use the Score trend and the underlying readings to discuss persistent changes with your care team.',
        ),
      ],
    );
  }

  String _measurementTip(MetricType metric) => switch (metric) {
    MetricType.bloodPressure =>
      'For home readings, use a validated upper-arm cuff. Sit quietly for five minutes and support your arm at heart level. Save both numbers with the time of measurement.',
    MetricType.bloodGlucose =>
      'Follow the testing method and schedule from your care team. Mark each reading as fasting, after a meal or at another time so you can compare readings taken under similar conditions.',
    MetricType.bodyWeight =>
      'When you track weight, use the same scale at about the same time of day and record the actual measurement date.',
  };

  ReportExplanation risk(ConditionRisk r) {
    if (r.withheld || r.risk == null) {
      final metric = r.requiredMetric;
      return ReportExplanation(
        'A risk indication for ${r.conditionName} is not available.',
        r.message ?? 'The report could not calculate a risk indication.',
        metric == null
            ? 'Use your existing care plan and ask your care team what to monitor for this condition.'
            : 'Record ${metric.label.toLowerCase()} in Tracking when you next measure it, then refresh the report. ${_measurementTip(metric)}',
      );
    }
    return ReportExplanation(
      'The model indicates ${r.risk!.toLowerCase()} risk for ${r.conditionName}.',
      '${r.topFactors.isEmpty ? 'No contributing factors were supplied.' : 'Main contributing factors: ${r.topFactors.join('; ')}.'} This is a model indication, not a diagnosis.',
      r.risk == 'High'
          ? 'Bring the recent measured readings and the factors listed here to your care team. Ask which readings to monitor and when to contact them about a change.'
          : 'Keep following your monitoring schedule. If the indication changes, check the dates and types of readings behind it and discuss any persistent change with your care team.',
    );
  }

  ReportExplanation forecast(
    MetricType metric,
    Forecast? f, {
    bool stale = false,
    bool insufficient = false,
    int? readingCount,
  }) {
    final points =
        f
            ?.points()
            .where(
              (p) => p.value.isFinite && p.lower.isFinite && p.upper.isFinite,
            )
            .toList() ??
        <ForecastPoint>[];
    points.sort((a, b) => a.date.compareTo(b.date));
    if (f == null || f.isWithheld() || insufficient || points.isEmpty) {
      final coverage = insufficient && readingCount != null
          ? 'The report loaded $readingCount of the ${AppConstants.forecastMinReadings} ${metric.label.toLowerCase()} readings needed to request a forecast. '
          : '';
      return ReportExplanation(
        'There is no usable forecast to interpret.',
        '${coverage}Missing or unavailable measurements limit what the report can predict.',
        '${_measurementTip(metric)} ${coverage.isEmpty ? 'Check the saved entries in Tracking and pull down to try the forecast again.' : 'Keep your usual monitoring routine and refresh after more readings are available.'}',
      );
    }
    final first = points.first, last = points.last;
    final delta = last.value - first.value;
    final direction =
        delta.toStringAsFixed(1) == '0.0' || delta.toStringAsFixed(1) == '-0.0'
        ? 'little change'
        : delta > 0
        ? 'an increase'
        : 'a decrease';
    final name = metric == MetricType.bloodPressure
        ? 'Systolic blood pressure'
        : metric.label;
    return ReportExplanation(
      '${stale ? 'The last saved forecast' : 'The forecast'} projects $direction in ${name.toLowerCase()} across its predicted dates.',
      'Predicted values run from ${first.value.toStringAsFixed(1)} to ${last.value.toStringAsFixed(1)} ${metric.unit}; the final prediction band is ${last.lower.toStringAsFixed(1)}-${last.upper.toStringAsFixed(1)} ${metric.unit}. The band reflects uncertainty. ${stale ? 'This forecast could not be refreshed. ' : ''}A projected direction alone does not establish improvement or worsening.',
      '${_measurementTip(metric)} Compare measured readings on the predicted dates with the chart. ${stale ? 'Pull down to refresh the saved forecast. ' : ''}Discuss persistent changes in your measured readings with your care team.',
    );
  }
}
