import 'package:physical_treatment_and_health_support_system/model/entity/enums.dart';

enum FoodGuidanceKind { restore, reduce, replace }

enum FoodGuidanceFocus {
  fibre,
  protein,
  calcium,
  sodium,
  sugar,
  energy,
  suitability,
}

/// A review of recorded portions, not an automatic prescription or log edit.
class FoodGuidanceAction {
  final String foodKey, foodName, reason, summary;
  final MealSlot slot;
  final FoodGuidanceKind kind;
  final FoodGuidanceFocus focus;
  final double loggedG, suggestedG;
  const FoodGuidanceAction({
    required this.foodKey,
    required this.foodName,
    required this.slot,
    required this.kind,
    required this.focus,
    required this.loggedG,
    required this.suggestedG,
    required this.reason,
    required this.summary,
  });
  String get label => switch (kind) {
    FoodGuidanceKind.restore => 'More / restore',
    FoodGuidanceKind.reduce => 'Less / smaller portion',
    FoodGuidanceKind.replace => 'Choose a replacement',
  };
  String get portion => kind == FoodGuidanceKind.replace
      ? '${slot.label}: $foodName — ${grams(loggedG)} g logged; replace this item'
      : '${slot.label}: $foodName — ${grams(loggedG)} g logged; review ${grams(suggestedG)} g';
  static String grams(double g) => g.toStringAsFixed(g % 1 == 0 ? 0 : 1);
}

class DailyFoodGuidance {
  final DateTime date;
  final String conclusion;
  final List<FoodGuidanceAction> actions;
  const DailyFoodGuidance(this.date, this.conclusion, this.actions);
}

class WeeklyFoodPriority {
  final FoodGuidanceAction example;
  final DateTime exampleDate;
  final List<DateTime> dates;
  final int mealCount;
  final double totalDifferenceG;

  const WeeklyFoodPriority(this.example, this.exampleDate, this.dates, this.mealCount, this.totalDifferenceG);

  String get title => example.foodName;
  String get coverage => '${mealCount} recorded ${mealCount == 1 ? 'meal' : 'meals'} across ${dates.length} ${dates.length == 1 ? 'day' : 'days'}';
  String get suggestedPortion => example.kind == FoodGuidanceKind.replace
      ? 'Choose a suitable alternative'
      : '${FoodGuidanceAction.grams(example.suggestedG)} g';
  String get weeklyDifference => '${FoodGuidanceAction.grams(totalDifferenceG)} g in total across the recorded meals';

}

class DietFoodGuidance {
  final String basis;
  final List<DailyFoodGuidance> days;
  final List<WeeklyFoodPriority> priorities;
  const DietFoodGuidance(this.basis, this.days, this.priorities);

  String? get nextMealSuggestion {
    final choices = suggestionsFor(null);
    if (choices.isEmpty) return null;
    final choice = choices.firstWhere(
      (c) => c.action.kind == FoodGuidanceKind.replace,
      orElse: () => choices.first,
    );
    final a = choice.action;
    return '${a.foodName} at ${a.slot.label.toLowerCase()}: ${FoodGuidanceAction.grams(a.loggedG)} g in the example meal. '
        '${a.reason}';
  }

  List<DietGuidanceChoice> suggestionsFor(DateTime? selectedDay) {
    final groups =
        <
          (String, MealSlot, FoodGuidanceKind, FoodGuidanceFocus),
          List<(FoodGuidanceAction, DateTime)>
        >{};
    for (final day in days) {
      if (selectedDay != null && day.date != selectedDay) continue;
      for (final action in day.actions) {
        final key = (action.foodKey, action.slot, action.kind, action.focus);
        (groups[key] ??= []).add((action, day.date));
      }
    }
    final options =
        [
          for (final group in groups.values)
            DietGuidanceChoice(
              group.last.$1,
              group.map((entry) => entry.$2).toSet().toList(),
            ),
        ]..sort((a, b) {
          final kind = b.action.kind.index.compareTo(a.action.kind.index);
          if (kind != 0 &&
              (a.action.kind == FoodGuidanceKind.replace ||
                  b.action.kind == FoodGuidanceKind.replace)) {
            return kind;
          }
          final dates = b.dates.length.compareTo(a.dates.length);
          return dates == 0
              ? a.action.foodKey.compareTo(b.action.foodKey)
              : dates;
        });
    return [
      ...options.where((choice) => choice.isMore).take(4),
      ...options.where((choice) => !choice.isMore).take(4),
    ];
  }
}

class DietGuidanceChoice {
  const DietGuidanceChoice(this.action, this.dates);

  final FoodGuidanceAction action;
  final List<DateTime> dates;

  bool get isMore => action.kind == FoodGuidanceKind.restore;
}
