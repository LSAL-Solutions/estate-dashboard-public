import 'dart:convert';

import 'package:estate_dashboard/console/console_state.dart';
import 'package:estate_dashboard/console/model/estate_data.dart';
import 'package:estate_dashboard/console/model/live_estate.dart';
import 'package:estate_dashboard/console/panels/estate_panel.dart';
import 'package:estate_dashboard/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

/// The live estate with the runbook the service generates for a managed Deployment: a READ
/// step, a restart ACTION, and scale / roll back PR steps.
Estate liveEstateWithRunbook() {
  final Map<String, dynamic> j = liveEstateJson();
  ((j['nodes'] as List).firstWhere((n) => (n as Map)['id'] == 'web') as Map<String, dynamic>)['runbook'] = [
    {'step': 'Show pods and recent events', 'kind': 'READ'},
    {'step': 'Rolling restart', 'kind': 'ACTION', 'action': {'kind': 'restart'}},
    {'step': 'Scale', 'kind': 'PR', 'action': {'kind': 'scale'}},
    {'step': 'Roll back', 'kind': 'PR', 'action': {'kind': 'rollback'}},
  ];
  return Estate.fromJson(j);
}

ConsoleState stateOf(WidgetTester tester) => tester.widget<ConsoleScope2>(find.byType(ConsoleScope2)).notifier!;

Finder field(String hint) => find.byWidgetPredicate((w) => w is TextField && w.decoration?.hintText == hint);

void main() {
  setUpAll(noRuntimeFonts);

  testWidgets('live: the pods table, the Actions block from the runbook, the Logs editor, and the sign-in gate', (tester) async {
    EstateData.current = liveEstateWithRunbook();
    await pumpConsole(tester, const EstateApp());
    final ConsoleState state = stateOf(tester);
    state.go(null);
    await settle(tester);
    // The pane shows the cluster until a node is chosen (choosing one moves the analyst, open on
    // the first alert, aside).
    state.select('edge');
    await settle(tester);
    expect(state.analystFor, isNull);

    // The edge has no workload: no pods to read, no actions, and the gate is said.
    expect(find.text('No events in the last tick'), findsOneWidget);
    expect(find.text('No actions: nothing managed runs behind this node.'), findsOneWidget);
    expect(find.text('Sign in through Cloudflare Access to act'), findsOneWidget);
    expect(find.text('Show all'), findsNothing);

    // Select the web cell and inject its workload detail: the fleet line counts real pods.
    state.select('web');
    await settle(tester);
    expect(find.text('Reading pods…'), findsOneWidget);
    state.setDetail('web', WorkloadDetail.fromJson(workloadJson()));
    await settle(tester);
    expect(find.text('2 pods · 1 not ready · 3 restarts'), findsOneWidget);
    expect(find.text('Reading pods…'), findsNothing);
    expect(find.textContaining('acting as'), findsNothing);

    // RECENT CHANGES = the workload's last two events, the Warning first.
    expect(find.textContaining('BackOff · Back-off restarting failed container (×3)'), findsOneWidget);
    expect(find.textContaining('Scheduled · Successfully assigned'), findsOneWidget);

    // The Actions block shows only the runbook's kinds; nothing the board invents.
    expect(find.widgetWithText(OutlinedButton, 'Restart'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Scale'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Roll back'), findsOneWidget);
    expect(find.text('Fail over'), findsNothing);
    expect(find.text('Scale out'), findsNothing);
    expect(find.text('Sign in through Cloudflare Access to act'), findsOneWidget);

    // Show all → the pods table: real rows, worst first, the crash loop in sight.
    await tester.tap(find.text('Show all'));
    await settle(tester);
    expect(find.textContaining('PODS · 2 · 1 not ready'), findsOneWidget);
    for (final column in ['POD', 'NODE', 'READY', 'RESTARTS', 'LAST REASON', 'AGE', 'CPU', 'MEM']) {
      expect(find.text(column), findsOneWidget);
    }
    expect(find.text('quantlay-web-7d9f8b6c4-x2k9z'), findsOneWidget);
    expect(find.text('quantlay-web-7d9f8b6c4-q7m2p'), findsOneWidget);
    expect(find.text('CrashLoopBackOff'), findsOneWidget);
    expect(find.text('0/1'), findsOneWidget);
    expect(find.text('1d 3h'), findsOneWidget);
    expect(find.text('48 MB'), findsOneWidget);

    // A row opens the Logs editor on that pod, with the live controls.
    await tester.tap(find.text('quantlay-web-7d9f8b6c4-q7m2p'));
    await settle(tester);
    expect(state.logs, isTrue);
    expect(state.logsPod, 'quantlay-web-7d9f8b6c4-q7m2p');
    expect(find.textContaining('LOGS · quantlay/quantlay-web · quantlay-web-7d9f8b6c4-q7m2p'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'nginx'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'init-config'), findsOneWidget);
    expect(find.widgetWithText(FilterChip, 'previous'), findsOneWidget);
    expect(find.widgetWithText(FilterChip, 'Follow'), findsOneWidget);
    expect(find.widgetWithText(FilterChip, 'timestamps'), findsOneWidget);
    expect(find.byType(SegmentedButton<int>), findsOneWidget);
    expect(find.text('2000'), findsOneWidget);
    expect(find.textContaining('0 LINES · 0 B · TAIL 100 · READ —'), findsOneWidget);
    expect(find.textContaining('LINES ARE SIMULATED'), findsNothing);
    await tester.tap(find.text('Close'));
    await settle(tester);
    expect(state.logs, isFalse);

    // The Runbook tab: READ opens the table, ACTION and PR steps pre-fill the block.
    state.showFleet(null);
    state.setShowAs(ShowAs.map);
    state.setTab(EstateTab.runbook);
    await settle(tester);
    expect(find.text('Show pods and events'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Dry run'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Open PR'), findsNWidgets(2));
    expect(find.text('Run'), findsNothing);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Open PR').last);
    await settle(tester);
    expect(state.pendingAction, 'rollback');
    expect(state.actionRevision, 11);
    expect(find.text('ROLL BACK · DEPLOYMENT quantlay/quantlay-web · PULL REQUEST'), findsOneWidget);
    expect(find.text('rev 11 · web@813c4046'), findsOneWidget);
    expect(find.text('Reason'), findsOneWidget);
    expect(find.text('Change ticket'), findsOneWidget);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Cancel'));
    await settle(tester);
    expect(state.pendingAction, isNull);

    // Scale: the stepper starts one above the current replicas.
    state.setTab(EstateTab.now);
    await settle(tester);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Scale'));
    await settle(tester);
    expect(find.text('SCALE · DEPLOYMENT quantlay/quantlay-web · PULL REQUEST'), findsOneWidget);
    // (the rail's badge counts three alerts too: the stepper's 3 is the panel's)
    expect(find.descendant(of: find.byType(EstatePanel), matching: find.text('3')), findsOneWidget);
    expect(find.text('from 2'), findsOneWidget);
    await tester.tap(find.widgetWithText(OutlinedButton, '−'));
    await settle(tester);
    expect(state.actionReplicas, 2);
    // The dry run waits for a reason and a CHG ticket.
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Dry run')).onPressed, isNull);
    await tester.enterText(field('why this, now'), 'one fewer cell');
    await tester.enterText(field('CHG-'), 'chg-9');
    await settle(tester);
    expect(state.actionReady, isTrue);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Dry run')).onPressed, isNotNull);

    await unmount(tester);
  });

  testWidgets('live with the service: acting as the writer, dry run → confirm → receipt, audit lines', (tester) async {
    EstateData.current = liveEstateWithRunbook();
    await pumpConsole(tester, const EstateApp());
    final ConsoleState state = stateOf(tester);
    final FakeOps ops = FakeOps();
    state.api = OpsApi('/api', client: ops.client);
    state.go(null);
    state.applyLive(liveEstateWithRunbook());
    await settle(tester);
    // The brief closed on an estate with alerts: the analyst opened on the first, the web cell.
    expect(state.analystFor, 'web');
    state.closeAnalyst();

    // Select the web cell: after the 200 ms debounce the detail and the audit lines arrive.
    state.select('web');
    await settle(tester);
    expect(find.text('acting as owner@quantlay.world'), findsOneWidget);
    expect(find.text('Sign in through Cloudflare Access to act'), findsNothing);
    expect(find.text('2 pods · 1 not ready · 3 restarts'), findsOneWidget);
    expect(find.textContaining('owner@quantlay.world · restart executed'), findsOneWidget);
    expect(find.textContaining('owner@quantlay.world · restart proposed: cells stuck (CHG-7)'), findsOneWidget);

    // Restart: reason + ticket → Dry run → the service's plan → Confirm → the receipt as a toast.
    await tester.tap(find.widgetWithText(OutlinedButton, 'Restart'));
    await settle(tester);
    expect(find.text('RESTART · DEPLOYMENT quantlay/quantlay-web · OPERATOR'), findsOneWidget);
    await tester.enterText(field('why this, now'), 'cells stuck');
    await tester.enterText(field('CHG-'), 'CHG-7');
    await settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Dry run'));
    await settle(tester);
    expect(find.text('DRY RUN · RISK LOW · OPERATOR · CHG-7'), findsOneWidget);
    expect(find.text('rolling restart of 2 pods of quantlay/quantlay-web (RollingUpdate, maxSurge 25%, maxUnavailable 25%)'), findsOneWidget);
    expect(find.text('quantlay-web-7d9f8b6c4-x2k9z · spark3 · restarts 3 · last CrashLoopBackOff'), findsOneWidget);
    expect(find.text('the restartedAt annotation is not owned by Flux; nothing to merge'), findsOneWidget);
    expect(find.text('About 2 min.'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Confirm')).onPressed, isNotNull);
    await tester.tap(find.widgetWithText(FilledButton, 'Confirm'));
    await settle(tester);
    expect(find.text('Restarted · generation 13 · by owner@quantlay.world'), findsOneWidget);
    expect(find.text('DRY RUN · RISK LOW · OPERATOR · CHG-7'), findsNothing);
    expect(state.decidedAsks['ask_1']?.executed, isTrue);

    // The Logs editor reads through the service: lines, the summary, the footer.
    await tester.tap(find.widgetWithText(FilledButton, 'Logs'));
    await settle(tester);
    // the lines are one selectable text, so a highlight runs across them and copies with its breaks
    expect(find.textContaining('WARN upstream slow 812 ms', findRichText: true), findsOneWidget);
    expect(find.byType(SelectionArea), findsOneWidget);

    // Copy all: nothing highlighted, so every line goes to the clipboard, and the toast says so.
    final List<MethodCall> clip = [];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      clip.add(call);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.tap(find.widgetWithText(OutlinedButton, 'Copy all'));
    await settle(tester);
    expect((clip.singleWhere((c) => c.method == 'Clipboard.setData').arguments as Map)['text'], '2026-10-02T09:15:01Z GET /health 200\nWARN upstream slow 812 ms\npanic: no');
    expect(find.text('Copied all 3 lines'), findsOneWidget);
    expect(find.text('2 of 3 lines match error · ERR · WARN · panic · Traceback.'), findsOneWidget);
    expect(find.textContaining('3 LINES · 61 B · TAIL 100 · READ '), findsOneWidget);
    await tester.tap(find.widgetWithText(FilterChip, 'previous'));
    await settle(tester);
    expect(ops.requests.lastWhere((r) => r.url.path == '/api/k8s/logs').url.queryParameters['previous'], '1');
    expect(find.textContaining('PREVIOUS CONTAINER'), findsOneWidget);

    await unmount(tester);
  });
}

/// The same fake service the API tests use (kept here so this file runs alone).
class FakeOps {
  FakeOps();
  final List<http.Request> requests = [];
  late final MockClient client = MockClient((request) async {
    requests.add(request);
    final String path = request.url.path;
    final Map<String, String> q = request.url.queryParameters;
    http.Response json(Object body, [int status = 200]) => http.Response(jsonEncode(body), status, headers: const {'content-type': 'application/json'});
    switch (path) {
      case '/api/whoami':
        return json({'email': 'owner@quantlay.world', 'via': 'cloudflare-access', 'writer': true});
      case '/api/k8s/workload':
        return json(workloadJson());
      case '/api/k8s/logs':
        return json({'namespace': q['ns'], 'pod': q['pod'], 'container': q['container'], 'previous': q['previous'] == '1', 'timestamps': false, 'tailLines': int.parse(q['tailLines']!), 'bytes': 61, 'truncated': false, 'at': 1759396000.5, 'log': '2026-10-02T09:15:01Z GET /health 200\nWARN upstream slow 812 ms\npanic: no\n'});
      case '/api/ops/actions':
        final Map<String, dynamic> body = jsonDecode(request.body) as Map<String, dynamic>;
        return json(askJson(kind: body['kind'].toString(), params: (body['params'] as Map).cast<String, dynamic>(), reason: body['reason'].toString(), ticket: body['ticket'].toString()), 201);
      case '/api/ops/asks/ask_1/approve':
        return json(askJson(status: 'executed', receipt: {'executedAt': '2026-10-02T09:16:00Z', 'by': 'estate-operator', 'approver': 'owner@quantlay.world', 'askId': 'ask_1', 'calls': <Object>[], 'observed': {'generation': 13}}));
      case '/api/ops/audit':
        return json({'rows': [auditJson(seq: 2, at: 1759396000, kind: 'action.executed', summary: 'restart executed'), auditJson(seq: 1, at: 1759395900, kind: 'action.proposed', summary: 'restart proposed: cells stuck (CHG-7)')]});
    }
    return http.Response('no such route', 500);
  });
}
