import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:physical_treatment_and_health_support_system/model/business_logic/health_insights_service/report_explanation_service.dart';
import 'package:physical_treatment_and_health_support_system/shared_client/api_client/api_client.dart';
import 'package:physical_treatment_and_health_support_system/view/common/report_explanation.dart';
import 'package:physical_treatment_and_health_support_system/view/health_report_view/health_report_step_help.dart';
import 'package:provider/provider.dart';
import '../integration_test/support/health_insights_fixture.dart';

void main() {
  testWidgets(
    'Diet Review uses the recorded meal recommendation on an insecure address',
    (tester) async {
      final fixture = (await tester.runAsync(HealthInsightsFixture.create))!;
      addTearDown(fixture.dispose);
      final topics = <String>[];
      final api = ApiClient(
        baseUrl: 'http://isolated.test',
        tokenProvider: () => 'fixture',
        httpClient: MockClient((request) async {
          topics.add((jsonDecode(request.body) as Map)['topic'] as String);
          return http.Response(
            '{"error":{"code":"guidance_unavailable"}}',
            503,
          );
        }),
      );
      await tester.pumpWidget(
        Provider<ApiClient>.value(value: api, child: fixture.base.app),
      );
      await tester.pumpAndSettle();

      Future<void> openSteps(String listKey) async {
        final list = find.byKey(PageStorageKey(listKey));
        await tester.scrollUntilVisible(
          find
              .descendant(of: list, matching: find.text('Suggested next steps'))
              .hitTestable(),
          220,
          scrollable: find
              .descendant(of: list, matching: find.byType(Scrollable))
              .first,
        );
        await tester.pumpAndSettle();
      }

      await openSteps('diet-weekly-review');
      expect(topics, isNot(contains('meal_logging')));
      expect(find.textContaining('Set an HTTPS address'), findsNothing);
      expect(find.textContaining('AI review is unavailable on this connection'), findsOneWidget);
      expect(
        find.textContaining('Pick an elapsed day with missing meal logs'),
        findsNothing,
      );

      await tester.tap(find.text('Meal & readings').hitTestable());
      await tester.pumpAndSettle();
      await openSteps('diet-health-patterns');
      expect(topics, isNot(contains('meal_reading_coverage')));
      expect(find.textContaining('A single reading is too uncertain'), findsOneWidget);
      expect(find.text('AI suggested next steps'), findsNothing);
    },
  );

  testWidgets('Data quality and Recovery use meaningful defaults when offline', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 1050);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final fixture = (await tester.runAsync(HealthInsightsFixture.create))!;
    addTearDown(fixture.dispose);
    final topics = <String>[];
    final api = ApiClient(
      baseUrl: 'http://isolated.test',
      tokenProvider: () => 'fixture',
      httpClient: MockClient((request) async {
        final topic = (jsonDecode(request.body) as Map)['topic'] as String;
        topics.add(topic);
        if (topic == 'reading_coverage') {
          return http.Response(
            '{"error":{"code":"guidance_unavailable"}}',
            503,
          );
        }
        return http.Response(
          jsonEncode({
            'topic': topic,
            'selection_confidence': 0.80,
            'steps': [
              'Review symptoms with your care team.',
              'Open Recovery.',
              'Check the dates.',
            ],
          }),
          200,
        );
      }),
    );
    await tester.pumpWidget(
      Provider<ApiClient>.value(value: api, child: fixture.app(tab: 2)),
    );
    await tester.pumpAndSettle();
    expect(topics, isEmpty);
    expect(
      find.textContaining('confirm it using your usual reliable device'),
      findsOneWidget,
    );
    expect(find.text('AI suggested next steps'), findsNothing);

    await tester.tap(find.text('Recovery').hitTestable());
    await tester.pumpAndSettle();
    expect(topics, isEmpty);
    expect(
      find.textContaining('Review the increase with your care team'),
      findsOneWidget,
    );
    expect(find.text('AI suggested next steps'), findsNothing);
  });

  testWidgets(
    'weekly report requests and retains the selected week’s AI next steps',
    (tester) async {
      final fixture = (await tester.runAsync(HealthInsightsFixture.create))!;
      addTearDown(fixture.dispose);
      var weeklyCalls = 0;
      final api = ApiClient(
        baseUrl: 'https://isolated.test',
        tokenProvider: () => 'fixture',
        httpClient: MockClient((request) async {
          expect(request.url.path, '/health-guidance/personalised');
          final body = jsonDecode(request.body) as Map;
          expect(body['context']['check_ins'], isNotEmpty);
          weeklyCalls++;
          return http.Response(jsonEncode({
            'feature': 'health', 'analysis_period': body['analysis_period'],
            'generated_at': '2026-11-20T14:00:00Z', 'source': 'ai',
            'selection_confidence': 0.94, 'overall_status': 'needs_attention',
            'data_sufficiency': 'partial', 'summary': 'Your recent check-ins show more difficulty.',
            'missing_information': [], 'positive_progress': [],
            'insights': [{
              'title': 'Review the movement that felt harder', 'priority': 'high',
              'current_situation': 'Your last two check-ins differ.',
              'supporting_data': [], 'why_it_matters': 'The change may affect the next session.',
              'recommended_actions': ['Discuss that movement before increasing exercise.'],
              'expected_benefit': 'Your care team can assess the movement.',
              'timeframe': 'Before the next session', 'monitoring': 'Compare how the movement feels.',
              'precautions': [], 'requires_professional_review': true,
            }],
          }), 200);
        }),
      );
      await tester.pumpWidget(
        Provider<ApiClient>.value(value: api, child: fixture.app(tab: 1)),
      );
      await tester.pumpAndSettle();
      final summary = find.byKey(const ValueKey('weekly-conclusion'));
      await tester.scrollUntilVisible(
        find.descendant(of: summary, matching: find.text('AI suggested next steps')),
        180,
        scrollable: find.descendant(
          of: find.byKey(const ValueKey('weekly-insights-list')),
          matching: find.byType(Scrollable),
        ).first,
      );
      await tester.pumpAndSettle();
      expect(weeklyCalls, 1);
      expect(find.descendant(of: summary, matching: find.text('Discuss that movement before increasing exercise.')), findsOneWidget);
      final pdf = await tester.runAsync(fixture.vm.exportReport);
      expect(pdf, isNotNull);
      final evidence = File(
        'build/health-insights-evidence/weekly-report-ai-fixture.pdf',
      );
      evidence.parent.createSync(recursive: true);
      evidence.writeAsBytesSync(pdf!);

      await tester.tap(find.byTooltip('Previous insights week'));
      await tester.pumpAndSettle();
      expect(fixture.vm.guidance.acceptedSteps, isEmpty);
    },
  );
  testWidgets(
    'guidance loads by topic and keeps the report visible on failure',
    (tester) async {
      final pending = Completer<http.Response>();
      var calls = 0;
      final api = ApiClient(
        baseUrl: 'http://isolated.test',
        tokenProvider: () => 'fixture',
        httpClient: MockClient((request) async {
          expect(request.url.path, '/health-guidance');
          expect(jsonDecode(request.body), {'topic': 'missing_records'});
          expect(request.headers['authorization'], 'Bearer fixture');
          if (calls++ == 0) return pending.future;
          return http.Response(
            jsonEncode({
              'topic': 'missing_records',
              'selection_confidence': 0.92,
              'steps': [
                'Open Tracking.',
                'Check the date.',
                'Refresh the report.',
              ],
            }),
            200,
          );
        }),
      );
      final explanation = const ReportExplanationService().health(null, []);
      await tester.pumpWidget(
        Provider<ApiClient>.value(
          value: api,
          child: MaterialApp(
            home: Scaffold(
              body: ListView(
                children: [
                  ReportExplanationBody(explanation),
                  HealthReportStepHelp(
                    topic: explanation.actions.first.guidanceTopic!,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      expect(calls, 0);
      await tester.tap(find.text('Explain this step'));
      await tester.pump();
      expect(find.text('Preparing explanation…'), findsOneWidget);
      expect(find.text('Check readings in Tracking'), findsOneWidget);
      pending.complete(
        http.Response('{"error":{"code":"guidance_unavailable"}}', 503),
      );
      await tester.pumpAndSettle();
      expect(find.text('Try explanation again'), findsOneWidget);
      expect(find.text('Check readings in Tracking'), findsOneWidget);
      await tester.tap(find.text('Try explanation again'));
      await tester.pumpAndSettle();
      expect(find.text('How to follow this step'), findsOneWidget);
      expect(find.text('1. Open Tracking.'), findsOneWidget);
      expect(find.text('3. Refresh the report.'), findsOneWidget);
      expect(calls, 2);
      expect(tester.takeException(), isNull);
    },
  );
}
