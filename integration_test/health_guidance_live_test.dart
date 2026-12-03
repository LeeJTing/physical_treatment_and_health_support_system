import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';
import 'package:physical_treatment_and_health_support_system/core/constants/app_constants.dart';
import 'package:physical_treatment_and_health_support_system/shared_client/api_client/api_client.dart';
import 'package:physical_treatment_and_health_support_system/view/diet_view/plan_comparison_panel.dart';
import 'package:provider/provider.dart';

import 'personalised_review_live_test.dart' as personalised;
import 'support/demo_app.dart';
import 'support/health_insights_fixture.dart';

// Only the walkthrough leaves the isolated demo app. USB forwards these
// two loopback ports to temporary FastAPI servers on the test computer.
const _liveUrl = 'http://127.0.0.1:8170';
const _unavailableUrl = 'http://127.0.0.1:8171';
const _dietPath = '${AppConstants.healthGuidancePath}/diet';

class _GuidanceTransport extends http.BaseClient {
  _GuidanceTransport(this._demo);

  final http.Client _demo;
  final http.Client _live = http.Client();
  final responses = <http.Response>[];
  final requestBodies = <Map<String, dynamic>>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (request.url.path != AppConstants.healthGuidancePath &&
        request.url.path != _dietPath) {
      return _demo.send(request);
    }
    requestBodies.add(jsonDecode((request as http.Request).body));
    final origin = request.url.origin;
    if (origin != _liveUrl && origin != _unavailableUrl) {
      throw StateError(
        'The live guidance test requires the USB loopback ports.',
      );
    }
    final response = await http.Response.fromStream(await _live.send(request));
    responses.add(response);
    return http.StreamedResponse(
      Stream.value(response.bodyBytes),
      response.statusCode,
      headers: response.headers,
    );
  }

  @override
  void close() {
    _live.close();
    _demo.close();
  }
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  personalised.main();
  const enabled =
      bool.fromEnvironment('E2E_TESTING') &&
      bool.fromEnvironment('E2E_LIVE_HEALTH_GUIDANCE');

  testWidgets('Health Report on Android falls back and retries with live Qwen', (
    tester,
  ) async {
    late ApiClient api;
    late _GuidanceTransport transport;
    await tester.runAsync(
      () => startDemo(
        createApi: (env) {
          transport = _GuidanceTransport(env.ai);
          return api = ApiClient(
            baseUrl: _unavailableUrl,
            tokenProvider: () => 'dev-token',
            httpClient: transport,
          );
        },
      ),
    );
    addTearDown(transport.close);

    await tester.pumpAndSettle();
    await tester.tap(find.text('Tracking').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Health Report').last);
    await tester.pumpAndSettle();

    final explain = find.text('Explain this step');
    await tester.scrollUntilVisible(
      explain.hitTestable(),
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(explain.hitTestable());
    await tester.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 35),
    );
    final retry = find.text('Try explanation again');
    expect(retry, findsOneWidget);
    expect(
      find.textContaining('You can follow the steps above'),
      findsOneWidget,
    );
    expect(transport.responses.single.statusCode, 503);
    expect(find.text('Check the records behind the score'), findsOneWidget);

    api.baseUrl = _liveUrl;
    await tester.ensureVisible(retry);
    await tester.pumpAndSettle();
    await tester.tap(retry.hitTestable());
    await tester.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 35),
    );

    expect(transport.responses.map((r) => r.statusCode), [503, 200]);
    final response =
        jsonDecode(transport.responses.last.body) as Map<String, dynamic>;
    expect(response['topic'], 'score_records');
    expect(response['selection_confidence'], greaterThanOrEqualTo(0.80));
    final steps = (response['steps'] as List).cast<String>();
    expect(steps, hasLength(3));
    final heading = find.text('How to follow this step');
    expect(heading, findsOneWidget);
    for (final (i, step) in steps.indexed) {
      expect(find.text('${i + 1}. $step'), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
    debugPrint(
      'Live Android Qwen score ${response['selection_confidence']} for ${response['topic']}.',
    );

    await _capture(binding, tester, 'health-report-qwen', heading);
  }, skip: !enabled);

  testWidgets('Diet Review shows live AI food choices with checked portions', (
    tester,
  ) async {
    final fixture = (await tester.runAsync(() async {
      final fixture = await HealthInsightsFixture.create();
      await fixture.base.vm.load();
      return fixture;
    }))!;
    addTearDown(fixture.dispose);
    final transport = _GuidanceTransport(http.Client());
    addTearDown(transport.close);
    await tester.pumpWidget(_withLiveApi(transport, fixture.base.app));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Plan comparison'));
    await tester.pumpAndSettle();

    await _waitForGuidance(tester, find.byType(PlanComparisonPanel));
    final index = transport.requestBodies.indexWhere(
      (body) => body.containsKey('choices'),
    );
    expect(index, greaterThanOrEqualTo(0));
    final reply = _accepted(transport.responses[index]);
    expect(reply['selected_indices'], hasLength(2));
    final choices = transport.requestBodies[index]['choices'] as List;
    expect(choices, isNotEmpty);
    for (final choice in choices.cast<Map<String, dynamic>>()) {
      expect(choice.keys, unorderedEquals(['kind', 'focus', 'days']));
    }
    expect(find.text('What to eat more of'), findsOneWidget);
    expect(find.text('What to eat less of or replace'), findsOneWidget);
    expect(
      find.textContaining('Tofu — 0 g logged; review 100 g'),
      findsWidgets,
    );
    expect(find.textContaining('Teh tarik — 250 g logged'), findsWidgets);
    await _capture(
      binding,
      tester,
      'diet-review-qwen',
      find.text('AI suggested next steps'),
    );
  }, skip: !enabled);
}

Widget _withLiveApi(_GuidanceTransport transport, Widget child) =>
    Provider<ApiClient>.value(
      value: ApiClient(
        baseUrl: _liveUrl,
        tokenProvider: () => 'dev-token',
        httpClient: transport,
      ),
      child: child,
    );

Map<String, dynamic> _accepted(http.Response response) {
  expect(response.statusCode, 200, reason: response.body);
  final reply = jsonDecode(response.body) as Map<String, dynamic>;
  expect(reply['selection_confidence'], greaterThanOrEqualTo(0.80));
  return reply;
}

Future<void> _waitForGuidance(
  WidgetTester tester,
  Finder panel, {
  Finder? section,
}) async {
  final result = find.descendant(
    of: section ?? panel,
    matching: find.text('AI suggested next steps'),
  );
  await tester.scrollUntilVisible(
    find.descendant(
      of: section ?? panel,
      matching: find.textContaining(RegExp(r'^(AI )?[Ss]uggested next steps$')),
    ),
    170,
    scrollable: find
        .descendant(of: panel, matching: find.byType(Scrollable))
        .first,
  );
  final deadline = DateTime.now().add(const Duration(seconds: 40));
  while (result.evaluate().isEmpty && DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(result, findsWidgets);
  expect(tester.takeException(), isNull);
}

Future<void> _capture(
  IntegrationTestWidgetsFlutterBinding binding,
  WidgetTester tester,
  String filename,
  Finder heading,
) async {
  await Scrollable.ensureVisible(tester.element(heading), alignment: 0.05);
  await binding.convertFlutterSurfaceToImage();
  await tester.pumpAndSettle();
  final image = await binding.takeScreenshot(filename);
  final file = File('${Directory.systemTemp.path}/$filename.png');
  await file.writeAsBytes(image);
  debugPrint('Saved phone screenshot ${file.path}.');
}
