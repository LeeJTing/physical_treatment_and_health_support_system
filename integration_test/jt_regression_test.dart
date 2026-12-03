import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'health_guidance_live_test.dart' as live_guidance;
import 'scenarios/diet_features.dart';
import 'scenarios/exercise_tracking_flows.dart';
import 'scenarios/health_insights_flows.dart';
import 'scenarios/plan_comparison_flows.dart';
import 'scenarios/tracking_graph_flows.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  group('Diet features', () {
    tearDown(binding.testTextInput.unregister);
    runDietFeatureTests();
  });
  group('Plan comparison', runPlanComparisonFlows);
  group('Tracking graph', runTrackingGraphFlows);
  group('Exercise tracking', runExerciseTrackingFlows);
  group('Health insights', runHealthInsightsFlows);
  group('Live local guidance', live_guidance.main);
}
