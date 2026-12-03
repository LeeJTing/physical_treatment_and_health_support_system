/// A record-based interpretation shared by the screen and exported report.
class ReportExplanation {
  final String conclusion, analysis, suggestion;
  final List<ReportAction> actions;
  final ReportGuidanceTopic? guidanceTopic;

  const ReportExplanation(
    this.conclusion,
    this.analysis,
    this.suggestion, {
    this.actions = const [],
    this.guidanceTopic,
  });
}

class ReportAction {
  final String title, detail;
  final ReportGuidanceTopic? guidanceTopic;

  const ReportAction(this.title, this.detail, {this.guidanceTopic});
}

enum ReportGuidanceTopic {
  missingRecords('missing_records'),
  bloodPressure('blood_pressure'),
  bloodGlucose('blood_glucose'),
  weight('weight'),
  activity('activity'),
  diet('diet'),
  scoreRecords('score_records'),
  weeklyLogs('weekly_logs'),
  weeklyComparison('weekly_comparison'),
  weeklyDifferences('weekly_differences'),
  weeklyRoutine('weekly_routine'),
  compareWeeks('compare_weeks'),
  nutritionReview('nutrition_review'),
  mealLogging('meal_logging'),
  exerciseHistory('exercise_history'),
  readingCoverage('reading_coverage'),
  readingHistory('reading_history'),
  recoveryCheckIns('recovery_check_ins'),
  recoveryChanges('recovery_changes'),
  mealReadingPairs('meal_reading_pairs'),
  mealReadingCoverage('meal_reading_coverage');

  const ReportGuidanceTopic(this.apiValue);

  final String apiValue;
}
