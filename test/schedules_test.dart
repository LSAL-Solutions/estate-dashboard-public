import 'dart:convert';

import 'package:estate_dashboard/console/console_state.dart';
import 'package:estate_dashboard/console/model/estate_data.dart';
import 'package:estate_dashboard/console/model/live_estate.dart';
import 'package:estate_dashboard/console/model/schedules.dart';
import 'package:estate_dashboard/console/views/schedules_live.dart';
import 'package:estate_dashboard/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

ConsoleState stateOf(WidgetTester tester) => tester.widget<ConsoleScope2>(find.byType(ConsoleScope2)).notifier!;

void main() {
  setUpAll(noRuntimeFonts);
  final DateTime now = DateTime.utc(2026, 10, 6, 7, 30);
  final double t = now.millisecondsSinceEpoch / 1000;

  Map<String, dynamic> answer() => {
        'object': 'QuantlaySchedulesV1',
        'now': t,
        'rows': [
          {'source': 'kubernetes', 'id': 'nemo-gym/dataset-fetch', 'namespace': 'nemo-gym', 'name': 'dataset-fetch', 'schedule': '0 2 * * *', 'timezone': 'UTC', 'words': 'daily at 02:00',
           'suspended': false, 'nextAt': t + 18.5 * 3600, 'active': 0, 'last': 'FAILED', 'managed': true, 'image': 'registry.local:5000/x@sha256:abc',
           'runs': [{'job': 'dataset-fetch-2', 'status': 'FAILED', 'startedAt': t - 5.5 * 3600, 'finishedAt': t - 5.4 * 3600}, {'job': 'dataset-fetch-1', 'status': 'SUCCEEDED', 'startedAt': t - 29.5 * 3600, 'finishedAt': t - 29 * 3600}]},
          {'source': 'kubernetes', 'id': 'nemo-gym/lora-sft', 'namespace': 'nemo-gym', 'name': 'lora-sft', 'schedule': '0 1 * * *', 'words': 'daily at 01:00', 'suspended': true, 'nextAt': null, 'runs': <Object>[]},
          {'source': 'dagster', 'id': 'dagster:quantlay-lab/ingest_hourly', 'namespace': 'ml', 'location': 'quantlay-lab', 'name': 'ingest_hourly', 'schedule': '0 * * * *', 'words': 'hourly at :00',
           'suspended': false, 'nextAt': t + 1800, 'last': 'SUCCESS', 'runs': [{'job': 'a81f02c4', 'status': 'SUCCESS', 'startedAt': t - 1800, 'finishedAt': t - 1500, 'url': 'http://dagster/runs/a81f'}]},
        ],
      };

  test('the service’s schedules read from the contract; the counts the page prints', () {
    final ScheduleBoard b = ScheduleBoard.fromJson(answer())!;
    expect((b.rows.length, b.suspended, b.failing, b.nextDay(now), b.sample), (3, 1, 1, 2, false));
    final ScheduleRow fetch = b.rows.first;
    expect((fetch.failing, fetch.cadence, fetch.runs.first.took, fetch.where), (true, 'daily at 02:00', const Duration(minutes: 6), 'nemo-gym'));
    expect(b.rows.last.where, 'Dagster · quantlay-lab');
    expect(ScheduleBoard.fromJson({'object': 'other'}), isNull);
    expect(whenNext(now.add(const Duration(minutes: 4)), now), 'in 4 min');
    expect(whenNext(now.add(const Duration(hours: 3, minutes: 5)), now), 'in 3 h 5 min');
    expect(agoWords(now.subtract(const Duration(hours: 5)), now), '5 h ago');
    final ScheduleBoard sample = ScheduleBoard.sampleAt(now);
    expect((sample.sample, sample.suspended, sample.failing), (true, 2, 1));
  });

  test('live: read from GET /schedules; an older service keeps the sample and says why', () async {
    int status = 200;
    final ConsoleState s = ConsoleState()
      ..api = OpsApi('/api', client: MockClient((r) async => r.url.path == '/api/schedules' ? http.Response(jsonEncode(answer()), status, headers: const {'content-type': 'application/json'}) : http.Response('', 404)));
    addTearDown(s.dispose);
    await s.loadSchedules();
    expect((s.scheduleBoard?.rows.length, s.schedulesError, s.schedules.sample), (3, null, false));
    status = 404;
    s.scheduleBoard = null;
    await s.loadSchedules();
    expect((s.schedulesError, s.schedules.sample), ('HTTP 404', true));
  });

  testWidgets('the page: readings, the next 24 h, filters, a schedule’s runs in the pane', (tester) async {
    await pumpConsole(tester, const EstateApp());
    final ConsoleState state = stateOf(tester);
    state.go('schedules');
    await settle(tester, frames: 6);
    expect(state.view, ConsoleView.schedules);
    expect(find.text('Schedules'), findsWidgets);
    expect(find.text('SAMPLE'), findsOneWidget);
    expect(find.text('8 on a clock'), findsOneWidget);
    expect(find.text('2 suspended'), findsOneWidget);
    expect(find.text('1 failed last time'), findsOneWidget);
    expect(find.text('Choose one to see its runs.'), findsOneWidget);

    await tester.tap(find.text('Suspended'));
    await settle(tester);
    expect(find.byKey(const ValueKey('schedule-nemo-gym/lora-sft-omni')), findsOneWidget);
    expect(find.byKey(const ValueKey('schedule-quantlay/odds-refresh')), findsNothing);

    await tester.tap(find.text('Failed last time'));
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('schedule-datalake/sources-poller')));
    await settle(tester);
    expect(state.scheduleSel, 'datalake/sources-poller');
    expect(find.text('RUNS KEPT'), findsOneWidget);
    expect(find.text('sources-poller-29340'), findsOneWidget);
    expect(find.text('every 6 hours at :15'), findsWidgets);
    await unmount(tester);
  });

  testWidgets('the rail carries Schedules; a phone finds it under More', (tester) async {
    await pumpConsole(tester, const EstateApp());
    expect(find.descendant(of: find.byType(NavigationRail), matching: find.text('Schedules')), findsOneWidget);
    await unmount(tester);

    tester.view.physicalSize = const Size(412, 880);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(() => EstateData.current = Estate.fixtures);
    await tester.runAsync(() async {
      await tester.pumpWidget(const EstateApp());
      await GoogleFonts.pendingFonts();
    });
    await settle(tester);
    stateOf(tester).go(null);
    await settle(tester);
    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('More')));
    await settle(tester, frames: 6);
    await tester.tap(find.text('Schedules'));
    await settle(tester, frames: 6);
    expect(stateOf(tester).view, ConsoleView.schedules);
    expect(tester.takeException(), isNull);
    await unmount(tester);
  });
}
