enum InsightPriority { urgent, high, medium, low }

class ReviewEvidence {
  const ReviewEvidence({
    required this.metric,
    required this.value,
    required this.unit,
    required this.source,
    this.target,
  });

  final String metric, unit, source;
  final Object value;
  final double? target;

  factory ReviewEvidence.fromJson(Map<String, dynamic> json) => ReviewEvidence(
    metric: json['metric'] as String,
    value: json['value'] as Object,
    unit: json['unit'] as String,
    source: json['source'] as String,
    target: (json['target'] as num?)?.toDouble(),
  );
}

class PersonalInsight {
  const PersonalInsight({
    required this.title,
    required this.priority,
    required this.situation,
    required this.evidence,
    required this.reason,
    required this.actions,
    required this.benefit,
    required this.timeframe,
    required this.monitoring,
    required this.precautions,
    required this.professionalReview,
  });

  final String title, situation, reason, benefit, timeframe, monitoring;
  final InsightPriority priority;
  final List<ReviewEvidence> evidence;
  final List<String> actions, precautions;
  final bool professionalReview;

  factory PersonalInsight.fromJson(Map<String, dynamic> json) => PersonalInsight(
    title: json['title'] as String,
    priority: InsightPriority.values.byName(json['priority'] as String),
    situation: json['current_situation'] as String,
    evidence: _objects(json['supporting_data'], ReviewEvidence.fromJson),
    reason: json['why_it_matters'] as String,
    actions: _strings(json['recommended_actions']),
    benefit: json['expected_benefit'] as String,
    timeframe: json['timeframe'] as String,
    monitoring: json['monitoring'] as String,
    precautions: _strings(json['precautions']),
    professionalReview: json['requires_professional_review'] as bool,
  );
}

class ProjectedFood {
  const ProjectedFood(this.slot, this.name, this.grams, this.estimated, this.source);

  final String slot, name, source;
  final double grams;
  final bool estimated;

  factory ProjectedFood.fromJson(Map<String, dynamic> json) => ProjectedFood(
    json['meal_slot'] as String,
    json['name'] as String,
    (json['grams'] as num).toDouble(),
    json['estimated'] as bool,
    json['source'] as String,
  );
}

class ProjectedNutrient {
  const ProjectedNutrient({
    required this.metric,
    required this.unit,
    this.logged,
    this.planned,
    this.projected,
    this.target,
    this.targetKind,
    this.remainingTarget,
    this.gap,
  });

  final String metric, unit;
  final String? targetKind;
  final double? logged, planned, projected, target, remainingTarget, gap;

  factory ProjectedNutrient.fromJson(Map<String, dynamic> json) => ProjectedNutrient(
    metric: json['metric'] as String,
    unit: json['unit'] as String,
    logged: (json['logged'] as num?)?.toDouble(),
    planned: (json['remaining_planned'] as num?)?.toDouble(),
    projected: (json['projected'] as num?)?.toDouble(),
    target: (json['target'] as num?)?.toDouble(),
    targetKind: json['target_kind'] as String?,
    remainingTarget: (json['remaining_target'] as num?)?.toDouble(),
    gap: (json['projected_gap'] as num?)?.toDouble(),
  );
}

class DailyNutritionProjection {
  const DailyNutritionProjection(this.day, this.logged, this.planned, this.nutrients, this.notes);

  final DateTime day;
  final List<ProjectedFood> logged, planned;
  final List<ProjectedNutrient> nutrients;
  final List<String> notes;

  factory DailyNutritionProjection.fromJson(Map<String, dynamic> json) =>
      DailyNutritionProjection(
        DateTime.parse(json['day'] as String),
        _objects(json['logged'], ProjectedFood.fromJson),
        _objects(json['remaining_plan'], ProjectedFood.fromJson),
        _objects(json['nutrients'], ProjectedNutrient.fromJson),
        _strings(json['notes']),
      );
}

class PersonalisedReview {
  const PersonalisedReview({
    required this.start,
    required this.end,
    required this.generatedAt,
    required this.usesAi,
    required this.status,
    required this.sufficiency,
    required this.summary,
    required this.insights,
    required this.progress,
    required this.missing,
    this.warning,
    this.projection,
    this.aiStatus,
  });

  final DateTime start, end, generatedAt;
  final bool usesAi;
  final String status, sufficiency, summary;
  final List<PersonalInsight> insights;
  final List<String> progress, missing;
  final String? warning;
  final DailyNutritionProjection? projection;
  final String? aiStatus;

  factory PersonalisedReview.fromJson(Map<String, dynamic> json) {
    final period = json['analysis_period'] as Map<String, dynamic>;
    final source = json['source'] as String;
    final confidence = json['selection_confidence'] as num?;
    if (source == 'ai' &&
        (confidence == null || !confidence.isFinite || confidence < 0.80 || confidence > 1)) {
      throw const FormatException('Invalid selection confidence');
    }
    if (source != 'ai' && source != 'rules') {
      throw const FormatException('Invalid source');
    }
    return PersonalisedReview(
      start: DateTime.parse(period['start_date'] as String),
      end: DateTime.parse(period['end_date'] as String),
      generatedAt: DateTime.parse(json['generated_at'] as String).toLocal(),
      usesAi: source == 'ai',
      aiStatus: json['ai_status'] as String?,
      status: json['overall_status'] as String,
      sufficiency: json['data_sufficiency'] as String,
      summary: json['summary'] as String,
      insights: _objects(json['insights'], PersonalInsight.fromJson),
      progress: _strings(json['positive_progress']),
      missing: _strings(json['missing_information']),
      warning: json['medical_warning'] as String?,
      projection: switch (json['projection']) {
        final Map<String, dynamic> projection => DailyNutritionProjection.fromJson(projection),
        null => null,
        _ => throw const FormatException('Invalid nutrition projection'),
      },
    );
  }
}

List<T> _objects<T>(Object? value, T Function(Map<String, dynamic>) read) =>
    (value as List).cast<Map<String, dynamic>>().map(read).toList(growable: false);

List<String> _strings(Object? value) => List<String>.from(value as List);
