import 'package:estate_dashboard/console/console_state.dart';
import 'package:estate_dashboard/console/model/estate_data.dart';
import 'package:estate_dashboard/console/overlays/table_view.dart';
import 'package:estate_dashboard/console/panels/estate_panel.dart';
import 'package:estate_dashboard/main.dart';
import 'package:estate_dashboard/theme/estate_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

ConsoleState stateOf(WidgetTester tester) => tester.widget<ConsoleScope2>(find.byType(ConsoleScope2)).notifier!;

/// The selection card on the right.
Finder inPanel(Finder f) => find.descendant(of: find.byType(EstatePanel), matching: f);

/// The table in the middle.
Finder inTable(Finder f) => find.descendant(of: find.byType(TableView), matching: f);

/// The console on the live estate with the ML workspace, the brief closed, [node] selected, and
/// every link captured instead of opened.
Future<(ConsoleState, List<Uri>)> pumpMl(WidgetTester tester, {Map<String, dynamic>? json, String node = 'k8s:ml/dagster-dagster-webserver'}) async {
  EstateData.current = Estate.fromJson(json ?? liveEstateWithMlJson());
  await pumpConsole(tester, const EstateApp());
  final ConsoleState state = stateOf(tester);
  final List<Uri> opened = [];
  state.openLink = (uri) async => opened.add(uri);
  state.go(null);
  state.select(node);
  await settle(tester);
  return (state, opened);
}

/// Scroll [f] into the panel's view and tap it.
Future<void> tapVisible(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await settle(tester);
  await tester.tap(f);
  await settle(tester);
}

Color? colorOf(WidgetTester tester, Finder f) => tester.widget<Text>(f).style?.color;

void main() {
  setUpAll(noRuntimeFonts);

  group('the ml block', () {
    test('parses the live values; absent is null; keys of the wrong shape read as absent', () {
      final MlWorkspace ml = Estate.fromJson(liveEstateWithMlJson()).ml!;
      expect(ml.uiUrl, 'https://ml.quantlay.world');
      expect(ml.readAt, 1790924040);
      expect(ml.failed, isFalse);

      // Locations: lab loaded; prod declared but not deployed (its error kept, not failing).
      expect(ml.locations.map((l) => l.label), ['quantmodel-lab · lab', 'quantmodel-prod · prod']);
      expect(ml.locations.map((l) => l.statusWord), ['LOADED', 'NOT DEPLOYED']);
      expect(ml.locations.map((l) => l.failing), [false, false]);
      expect(ml.locations[1].status, 'ERROR');
      expect(ml.locations[1].error, startsWith('DagsterUserCodeUnreachableError: Could not reach user code server'));
      expect(ml.locations[0].url, 'https://ml.quantlay.world/locations/quantmodel-lab');

      // Runs, newest first: id8, status and its kind, duration, age at the read, origin.
      expect(ml.runs.map((r) => r.id8), ['ed8c119d', '2e132acd', 'e7c07af7', '41673aeb']);
      expect(ml.runs.map((r) => r.job).toSet(), {'nflverse_ingest'});
      expect(ml.runs.map((r) => r.status), ['SUCCESS', 'FAILURE', 'FAILURE', 'FAILURE']);
      expect(ml.runs.map((r) => r.statusKind), ['ok', 'failed', 'failed', 'failed']);
      expect(ml.runs.map((r) => r.durationWords), ['16.3 s', '6.3 s', '6.2 s', '0.0 s']);
      expect(ml.runs.map((r) => ml.ageWords(r.startedAt)), ['5m ago', '20m ago', '33m ago', '1h 4m ago']);
      expect(ml.runs.map((r) => r.env).toSet(), {'lab'});
      expect(ml.runs[0].launchedBy, 'first-run-check');
      expect(ml.runs[0].pool, isNull);
      expect(ml.runs[0].origin, 'first-run-check');
      expect(ml.runs[2].origin, 'schedule nflverse_ingest_on_update_times · pool ingest');
      expect(ml.runs[0].endedAt, 1790923740.7282);
      expect(ml.run('e7c07af7-bec5-4b22-af8c-80c9f41f90e5')?.url, 'https://ml.quantlay.world/runs/e7c07af7-bec5-4b22-af8c-80c9f41f90e5');
      expect(ml.run('absent'), isNull);

      // Counts, pools, the run queue.
      expect((ml.queued, ml.running, ml.succeeded24h, ml.failed24h), (0, 0, 1, 3));
      expect(ml.runsCaption, 'RUNS · LAST 24 H · 1 SUCCEEDED · 3 FAILED');
      expect(ml.pools.map((p) => p.words), ['gpu 0/1', 'ingest 0/1', 'refresh 0/1']);
      expect(ml.maxConcurrentRuns, 3);
      expect(ml.poolsWords, 'gpu 0/1 · ingest 0/1 · refresh 0/1');
      expect(ml.ceilingWords, 'max 3 runs at once');
      expect(ml.poolsLine, 'gpu 0/1 · ingest 0/1 · refresh 0/1 · max 3 runs at once');

      // Assets: the materialized one first whatever the service's order, ten never materialized.
      expect(ml.assets, hasLength(11));
      final MlAsset snapshot = ml.materialized.single;
      expect(snapshot.key, 'nflverse_snapshot');
      expect(snapshot.group, 'nflverse');
      expect(snapshot.lastRunId, startsWith('ed8c119d'));
      expect(ml.ageWords(snapshot.lastMaterializedAt), '5m ago');
      expect(snapshot.late, isFalse);
      expect(snapshot.checks.single.statusKind, 'ok');
      expect(snapshot.checks.single.words, '✓ snapshot_holds_current_releases');
      expect(ml.neverMaterialized, hasLength(10));
      expect(ml.neverMaterialized.every((a) => a.key.startsWith('nflverse/') && a.checks.isEmpty), isTrue);

      // The schedule; no sensors.
      final MlSchedule s = ml.schedules.single;
      expect(s.name, 'nflverse_ingest_on_update_times');
      expect(s.running, isTrue);
      expect(s.cronWords, '20 0,6,12,18 * * * · 20 7 * * * · 20 4 * * * · 0 21 * * 0 · 20 10 * * * (UTC)');
      expect(s.nextTickAt, 1790925600);
      expect(ml.sensors, isEmpty);

      // Absent or not an object: nothing ML.
      expect(Estate.fromJson(liveEstateJson()).ml, isNull);
      expect(Estate.fromJson(liveEstateWithMlJson(withMl: false)).ml, isNull);
      expect(MlWorkspace.fromJson('nope'), isNull);
      expect(EstateData.ml, isNull);
      final MlWorkspace bare = MlWorkspace.fromJson(<String, dynamic>{})!;
      expect(bare.failed, isFalse);
      expect(bare.runs, isEmpty);
      expect(bare.poolsLine, isNull);
      expect(bare.runsCaption, 'RUNS');
      final MlWorkspace odd = MlWorkspace.fromJson({'runs': 'none', 'counts': [1], 'readAt': '1790924040', 'locations': [{'name': 'x'}], 'error': '', 'schedules': [{'name': 's', 'cron': '0 * * * *'}]})!;
      expect(odd.runs, isEmpty);
      expect(odd.queued, isNull);
      expect(odd.readAt, 1790924040);
      expect(odd.locations.single.statusWord, 'NOT READ');
      expect(odd.locations.single.deployed, isTrue);
      expect(odd.failed, isFalse);
      expect(odd.schedules.single.cron, ['0 * * * *']);
    });

    test('status kinds, durations, ages, a pool with a queue, lateness, the order of the assets', () {
      MlRun run(String status) => MlRun.fromJson({'id': 'abcdef0123', 'status': status});
      expect(
        ['QUEUED', 'NOT_STARTED', 'STARTING', 'STARTED', 'SUCCESS', 'FAILURE', 'CANCELING', 'CANCELED', 'MANAGED', 'success'].map((s) => run(s).statusKind),
        ['queued', 'queued', 'running', 'running', 'ok', 'failed', 'cancelled', 'cancelled', 'unknown', 'ok'],
      );
      expect(run('QUEUED').id8, 'abcdef01');
      expect(run('QUEUED').durationWords, '—');
      expect([null, -1, 0, 16.257, 59.97, 125, 3725].map(MlRun.durationOf), ['—', '0.0 s', '0.0 s', '16.3 s', '1m 00s', '2m 05s', '1h 02m']);
      expect(['SUCCEEDED', 'FAILED', 'EXECUTION_FAILED', 'IN_PROGRESS', 'SKIPPED', ''].map((s) => MlCheck(name: 'c', status: s).statusKind), ['ok', 'failed', 'failed', 'running', 'cancelled', 'unknown']);

      // Ages count from the read, never into the future.
      const MlWorkspace at = MlWorkspace(readAt: 10000);
      expect(at.ageWords(null), '—');
      expect(at.ageWords(9958), '42s ago');
      expect(at.ageWords(10005), '0s ago');
      expect(at.ageWords(10000 - 3 * 86400 - 7200), '3d 2h ago');

      final MlWorkspace busy = MlWorkspace.fromJson({
        'pools': [{'pool': 'gpu', 'limit': 1, 'running': 1, 'queued': 2}, {'pool': 'ingest', 'limit': null, 'running': 0, 'queued': 0}],
        'maxConcurrentRuns': 1,
        'counts': {'queued': 2, 'running': 1, 'succeeded24h': 0, 'failed24h': 0},
      })!;
      expect(busy.poolsLine, 'gpu 1/1 · 2 queued · ingest 0/— · max 1 run at once');
      expect(busy.runsCaption, 'RUNS · 1 RUNNING · 2 QUEUED · LAST 24 H · 0 SUCCEEDED · 0 FAILED');

      final MlAsset late = MlAsset.fromJson({'key': 'a/b', 'lastMaterializedAt': 1, 'minutesLate': 65, 'checks': [{'name': 'fresh', 'status': 'FAILED'}]});
      expect(late.late, isTrue);
      expect(late.lateWords, 'LATE 1h 5m');
      expect(late.needsAttention, isTrue);
      expect(late.checks.single.words, '✗ fresh');
      final MlWorkspace order = MlWorkspace.fromJson({'assets': [{'key': 'old', 'lastMaterializedAt': 100}, {'key': 'new', 'lastMaterializedAt': 300}, {'key': 'late', 'lastMaterializedAt': 50, 'minutesLate': 3}, {'key': 'never'}]})!;
      expect(order.materialized.map((a) => a.key), ['late', 'new', 'old']);
      expect(order.neverMaterialized.single.key, 'never');

      expect(MlWorkspace.fromJson({'error': 'GraphQL read failed'})!.failed, isTrue);

      // The nodes of the workspace: the ns:ml group or a k8s:ml/ id.
      final Estate e = Estate.fromJson(liveEstateWithMlJson());
      expect([for (final n in e.nodes) if (n.inMlNamespace) n.id], ['k8s:ml/dagster-dagster-webserver', 'k8s:ml/dagster-daemon', 'k8s:ml/dagster-postgresql', 'k8s:ml/quantmodel-lab']);
      expect(ServiceNode.fromJson({'id': 'k8s:ml/x', 'group': 'host:spark1'}).inMlNamespace, isTrue);
      expect(ServiceNode.fromJson({'id': 'mlflow', 'group': 'ns:mlops'}).inMlNamespace, isFalse);
    });
  });

  testWidgets('an ml node: ML WORKSPACE · DAGSTER above the readings, in the panel\'s captions and rows; a non-ml node and an estate without the block show none', (tester) async {
    final (ConsoleState state, _) = await pumpMl(tester);
    final ColorScheme scheme = Theme.of(tester.element(find.byType(EstatePanel))).colorScheme;

    expect(inPanel(find.text('ML WORKSPACE · DAGSTER')), findsOneWidget);
    expect(inPanel(find.text('ml.quantlay.world · read ${clockWords(1790924040)}')), findsOneWidget);
    expect(inPanel(find.widgetWithText(TextButton, 'Open in Dagster ↗')), findsOneWidget);
    // Above the generic readings, which stay.
    expect(tester.getTopLeft(find.text('SCHEDULES')).dy, lessThan(tester.getTopLeft(find.text('THROUGHPUT')).dy));
    expect(tester.getTopLeft(find.text('ML WORKSPACE · DAGSTER')).dy, lessThan(tester.getTopLeft(find.text('LOCATIONS')).dy));
    expect(find.text('UPSTREAM · DOWNSTREAM'), findsOneWidget);

    // LOCATIONS: LOADED in the ink, NOT DEPLOYED muted; no error colour for a location never deployed.
    expect(find.text('LOCATIONS'), findsOneWidget);
    expect(find.text('quantmodel-lab · lab'), findsOneWidget);
    expect(find.text('quantmodel-prod · prod'), findsOneWidget);
    expect(colorOf(tester, find.text('LOADED')), scheme.onSurface);
    expect(colorOf(tester, find.text('NOT DEPLOYED')), EstateColors.light.mutedInk);
    expect(find.text('ERROR'), findsNothing);
    expect(find.textContaining('DagsterUserCodeUnreachableError'), findsNothing);

    // POOLS: running/limit per pool, then the run queue's ceiling.
    expect(find.text('POOLS'), findsOneWidget);
    expect(find.text('gpu 0/1 · ingest 0/1 · refresh 0/1'), findsOneWidget);
    expect(find.text('max 3 runs at once'), findsOneWidget);
    expect(colorOf(tester, find.text('max 3 runs at once')), EstateColors.light.mutedInk);

    // RUNS: the counts in the caption; a status chip, the job, env · duration · age per run.
    expect(find.text('RUNS · LAST 24 H · 1 SUCCEEDED · 3 FAILED'), findsOneWidget);
    expect(inPanel(find.widgetWithText(Chip, 'SUCCESS')), findsOneWidget);
    expect(inPanel(find.widgetWithText(Chip, 'FAILURE')), findsNWidgets(3));
    expect(inPanel(find.text('nflverse_ingest')), findsNWidgets(4));
    for (final line in ['lab · 16.3 s · 5m ago', 'lab · 6.3 s · 20m ago', 'lab · 6.2 s · 33m ago', 'lab · 0.0 s · 1h 4m ago']) {
      expect(find.text(line), findsOneWidget);
    }
    expect(colorOf(tester, inPanel(find.text('SUCCESS'))), scheme.onSurface);
    expect(colorOf(tester, inPanel(find.text('FAILURE')).first), scheme.error);
    expect(find.byTooltip('Run e7c07af7 · schedule nflverse_ingest_on_update_times · pool ingest · open in Dagster ↗'), findsOneWidget);
    expect(find.byTooltip('Run ed8c119d · first-run-check · open in Dagster ↗'), findsOneWidget);

    // ASSETS: the materialized one with its age and its check chip, then one muted line.
    expect(find.text('ASSETS · 1 OF 11 MATERIALIZED'), findsOneWidget);
    expect(find.text('nflverse_snapshot'), findsOneWidget);
    expect(inPanel(find.text('5m ago')), findsOneWidget);
    expect(find.widgetWithText(Chip, '✓ snapshot_holds_current_releases'), findsOneWidget);
    expect(colorOf(tester, find.text('✓ snapshot_holds_current_releases')), scheme.onSurface);
    expect(find.byTooltip('check snapshot_holds_current_releases · SUCCEEDED'), findsOneWidget);
    expect(find.text('+10 never materialized'), findsOneWidget);
    expect(colorOf(tester, find.text('+10 never materialized')), EstateColors.light.mutedInk);
    expect(find.textContaining('nflverse/'), findsNothing);
    expect(find.textContaining(RegExp(r'\bLATE\b')), findsNothing);

    // SCHEDULES: the name, RUNNING, the next tick in the reader's time; the crons in the tooltip.
    expect(find.text('SCHEDULES'), findsOneWidget);
    expect(find.text('nflverse_ingest_on_update_times'), findsOneWidget);
    expect(find.text('RUNNING'), findsOneWidget);
    expect(find.text('next ${clockWords(1790925600)}'), findsOneWidget);
    expect(find.byTooltip('nflverse_ingest_on_update_times · 20 0,6,12,18 * * * · 20 7 * * * · 20 4 * * * · 0 21 * * 0 · 20 10 * * * (UTC)'), findsOneWidget);

    // A row is one link for a screen reader, its status word included; a chip is no checkbox.
    final SemanticsHandle semantics = tester.ensureSemantics();
    await settle(tester);
    expect(
      tester.getSemantics(find.text('lab · 16.3 s · 5m ago')),
      isSemantics(isLink: true, hasTapAction: true, label: 'SUCCESS\nnflverse_ingest\nlab · 16.3 s · 5m ago', tooltip: 'Run ed8c119d · first-run-check · open in Dagster ↗'),
    );
    expect(find.bySemanticsLabel('SUCCESS'), findsNothing);
    expect(find.bySemanticsLabel('FAILURE'), findsNothing);
    semantics.dispose();

    // Every ml node carries it on the Now tab only.
    state.select('k8s:ml/dagster-postgresql');
    await settle(tester);
    expect(find.text('ML WORKSPACE · DAGSTER'), findsOneWidget);
    state.setTab(EstateTab.slo);
    await settle(tester);
    expect(find.text('ML WORKSPACE · DAGSTER'), findsNothing);
    state.setTab(EstateTab.now);

    // A node outside ns ml: none of it; its Now tab is as before.
    state.select('web');
    await settle(tester);
    expect(find.text('ML WORKSPACE · DAGSTER'), findsNothing);
    expect(find.text('Open in Dagster ↗'), findsNothing);
    expect(find.text('LOCATIONS'), findsNothing);
    expect(find.text('THROUGHPUT'), findsOneWidget);

    // An estate without the block: an ml node shows nothing ML.
    state.select('k8s:ml/quantmodel-lab');
    state.applyLive(Estate.fromJson(liveEstateWithMlJson(withMl: false)));
    await settle(tester);
    expect(state.sel, 'k8s:ml/quantmodel-lab');
    expect(find.text('quantmodel-lab'), findsWidgets);
    expect(find.text('ML WORKSPACE · DAGSTER'), findsNothing);
    expect(find.text('Open in Dagster ↗'), findsNothing);
    expect(find.text('THROUGHPUT'), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('a deployed location that does not load is the one location in the error colour, with its error', (tester) async {
    final Map<String, dynamic> ml = mlJson();
    ((ml['locations'] as List)[1] as Map<String, dynamic>)['deployed'] = true;
    await pumpMl(tester, json: liveEstateWithMlJson(ml: ml));
    final ColorScheme scheme = Theme.of(tester.element(find.byType(EstatePanel))).colorScheme;
    expect(find.text('NOT DEPLOYED'), findsNothing);
    expect(colorOf(tester, find.text('ERROR')), scheme.error);
    expect(colorOf(tester, find.text('DagsterUserCodeUnreachableError: Could not reach user code server. gRPC Error code: UNAVAILABLE')), scheme.error);
    expect(colorOf(tester, find.text('LOADED')), scheme.onSurface);
    expect(colorOf(tester, find.text('quantmodel-prod · prod')), scheme.onSurface);
    await unmount(tester);
  });

  testWidgets('pools with a queue, a run in progress, a late asset with a failed check, a stopped schedule', (tester) async {
    final Map<String, dynamic> ml = mlJson();
    ml['pools'] = [{'pool': 'gpu', 'limit': 1, 'running': 1, 'queued': 2}, {'pool': 'ingest', 'limit': 1, 'running': 0, 'queued': 0}];
    ml['counts'] = {'queued': 2, 'running': 1, 'succeeded24h': 1, 'failed24h': 3};
    (ml['runs'] as List).insert(0, {'id': 'a1b2c3d4-0000-4000-8000-000000000000', 'job': 'refresh_hypervolume', 'status': 'STARTED', 'env': 'lab', 'startedAt': 1790923980.0, 'endedAt': null, 'durationS': null, 'pool': 'gpu', 'url': 'https://ml.quantlay.world/runs/a1b2c3d4-0000-4000-8000-000000000000'});
    (ml['runs'] as List).insert(0, {'id': 'b2c3d4e5-0000-4000-8000-000000000000', 'job': 'refresh_hypervolume', 'status': 'QUEUED', 'env': 'lab', 'startedAt': null, 'pool': 'gpu'});
    final Map<String, dynamic> snapshot = (ml['assets'] as List).cast<Map<String, dynamic>>().firstWhere((a) => a['key'] == 'nflverse_snapshot');
    snapshot['minutesLate'] = 12;
    (snapshot['checks'] as List).add({'name': 'rows_match_release', 'status': 'FAILED'});
    ml['schedules'] = [
      {'name': 'nflverse_ingest_on_update_times', 'location': 'quantmodel-lab', 'cron': ['20 7 * * *'], 'timezone': 'UTC', 'status': 'STOPPED', 'nextTickAt': null},
    ];
    await pumpMl(tester, json: liveEstateWithMlJson(ml: ml));
    final ColorScheme scheme = Theme.of(tester.element(find.byType(EstatePanel))).colorScheme;

    expect(find.text('gpu 1/1 · 2 queued · ingest 0/1'), findsOneWidget);
    expect(find.text('max 3 runs at once'), findsOneWidget);
    expect(find.text('RUNS · 1 RUNNING · 2 QUEUED · LAST 24 H · 1 SUCCEEDED · 3 FAILED'), findsOneWidget);
    // The last six of six runs: the queued and the started first.
    expect(inPanel(find.byType(Chip)).evaluate().length, 6 + 3);
    expect(colorOf(tester, inPanel(find.text('STARTED'))), scheme.tertiary);
    expect(colorOf(tester, inPanel(find.text('QUEUED'))), scheme.onSurfaceVariant);
    expect(find.text('lab · 1m ago'), findsOneWidget);
    expect(find.text('lab'), findsOneWidget);
    // The late asset: LATE in the tertiary role, the failed check in the error role.
    expect(colorOf(tester, find.text('LATE 12m')), scheme.tertiary);
    expect(colorOf(tester, find.text('✗ rows_match_release')), scheme.error);
    expect(find.byTooltip('12 min past its freshness policy'), findsOneWidget);
    // A stopped schedule has no next tick.
    expect(colorOf(tester, find.text('STOPPED')), EstateColors.light.mutedInk);
    expect(find.textContaining('next '), findsNothing);
    await unmount(tester);
  });

  testWidgets('a status chip measures again when a font finishes loading (the web loads the bundled faces after the first frame)', (tester) async {
    await pumpMl(tester);
    final Finder chip = inPanel(find.widgetWithText(Chip, 'SUCCESS'));
    final RenderBox before = tester.renderObject<RenderBox>(chip);
    final Size size = tester.getSize(chip);
    final int generation = (tester.widget<Chip>(chip).key! as ValueKey<int>).value;
    await tester.binding.handleSystemMessage(<String, dynamic>{'type': 'fontsChange'});
    await settle(tester);
    expect((tester.widget<Chip>(chip).key! as ValueKey<int>).value, generation + 1);
    // A new chip, laid out afresh, the same size once the face is the same.
    expect(identical(tester.renderObject<RenderBox>(chip), before), isFalse);
    expect(tester.getSize(chip), size);
    await unmount(tester);
  });

  testWidgets('every link opens in a new tab through the injectable opener: the Dagster UI, a run, an asset, a location', (tester) async {
    final (ConsoleState state, List<Uri> opened) = await pumpMl(tester);

    await tapVisible(tester, find.text('Open in Dagster ↗'));
    expect(opened, [Uri.parse('https://ml.quantlay.world')]);

    await tapVisible(tester, find.text('lab · 6.2 s · 33m ago'));
    expect(opened.last.toString(), 'https://ml.quantlay.world/runs/e7c07af7-bec5-4b22-af8c-80c9f41f90e5');
    // The chip says, the row acts: a tap on the chip opens the same run.
    await tapVisible(tester, inPanel(find.text('SUCCESS')));
    expect(opened.last.toString(), 'https://ml.quantlay.world/runs/ed8c119d-1f7a-4b46-8744-f9142df40d4f');

    await tapVisible(tester, find.text('nflverse_snapshot'));
    expect(opened.last.toString(), 'https://ml.quantlay.world/assets/nflverse_snapshot');

    await tapVisible(tester, find.text('quantmodel-lab · lab'));
    expect(opened.last.toString(), 'https://ml.quantlay.world/locations/quantmodel-lab');
    expect(opened, hasLength(5));

    // Rows without a page open nothing: the schedule, the never-materialized count.
    await tapVisible(tester, find.text('nflverse_ingest_on_update_times'));
    await tapVisible(tester, find.text('+10 never materialized'));
    expect(opened, hasLength(5));

    // An open the browser refuses is said in a toast; a link that is not http(s) is never opened.
    state.openLink = (uri) async => throw StateError('blocked');
    await tapVisible(tester, find.text('Open in Dagster ↗'));
    expect(find.text('Could not open the Dagster UI · https://ml.quantlay.world'), findsOneWidget);
    state.openLink = (uri) async => opened.add(uri);
    await state.openUrl('javascript:alert(1)', what: 'that run');
    expect(state.toast, 'No link for that run');
    await state.openUrl(null, what: 'that asset');
    expect(state.toast, 'No link for that asset');
    expect(opened, hasLength(5));

    // The default opener is url_launcher in a new tab.
    final ConsoleState fresh = ConsoleState(reducedMotion: true);
    expect(fresh.openLink, ConsoleState.openInNewTab);
    fresh.dispose();

    await unmount(tester);
  });

  testWidgets('Show all on an ml node: the runs table RUN · JOB · STATUS · ENV · POOL · STARTED · DURATION; a row opens its run; Pods and back', (tester) async {
    final (ConsoleState state, List<Uri> opened) = await pumpMl(tester);
    expect(find.byTooltip('Every Dagster run read, newest first'), findsOneWidget);
    await tester.tap(find.text('Show all'));
    await settle(tester);
    expect(state.showAs, ShowAs.list);
    expect(state.fleet, 'k8s:ml/dagster-dagster-webserver');
    expect(state.fleetRuns, isTrue);
    expect(find.text('DAGSTER RUNS · 4 · 3 failed · newest first · a row opens it in Dagster'), findsOneWidget);
    for (final column in ['RUN', 'JOB', 'STATUS', 'ENV', 'POOL', 'STARTED', 'DURATION']) {
      expect(inTable(find.text(column)), findsOneWidget);
    }
    for (final id8 in ['ed8c119d', '2e132acd', 'e7c07af7', '41673aeb']) {
      expect(inTable(find.text(id8)), findsOneWidget);
    }
    expect(inTable(find.text('nflverse_ingest')), findsNWidgets(4));
    expect(inTable(find.text('lab')), findsNWidgets(4));
    expect(inTable(find.text('ingest')), findsOneWidget);
    expect(inTable(find.text('—')), findsNWidgets(3));
    expect(inTable(find.text('${clockWords(1790922050.239535)} · 33m ago')), findsOneWidget);
    for (final d in ['16.3 s', '6.3 s', '6.2 s', '0.0 s']) {
      expect(inTable(find.text(d)), findsOneWidget);
    }
    // A failure's STATUS in the table's accent; a success in the ink.
    final ColorScheme scheme = Theme.of(tester.element(find.byType(TableView))).colorScheme;
    expect(colorOf(tester, inTable(find.text('SUCCESS'))), scheme.onSurface);
    expect(colorOf(tester, inTable(find.text('FAILURE')).first), scheme.primary);

    // A row opens its run in Dagster.
    await tester.tap(inTable(find.text('e7c07af7')));
    await settle(tester);
    expect(opened.single.toString(), 'https://ml.quantlay.world/runs/e7c07af7-bec5-4b22-af8c-80c9f41f90e5');
    expect(state.fleetRuns, isTrue);

    // The node's pods are one tap away, and its runs one tap back.
    await tester.tap(find.widgetWithText(OutlinedButton, 'Pods'));
    await settle(tester);
    expect(state.fleetRuns, isFalse);
    expect(find.text('PODS · READING…'), findsOneWidget);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Dagster runs'));
    await settle(tester);
    expect(state.fleetRuns, isTrue);
    expect(find.text('DAGSTER RUNS · 4 · 3 failed · newest first · a row opens it in Dagster'), findsOneWidget);

    // The Runbook's READ step still opens the pods.
    state.setTab(EstateTab.runbook);
    await settle(tester);
    await tapVisible(tester, find.text('Show pods and events'));
    expect(state.fleetRuns, isFalse);

    // Back to every service; a node outside ns ml keeps its pods table and no switch.
    await tester.tap(find.text('← All services'));
    await settle(tester);
    expect(state.fleet, isNull);
    expect(state.fleetRuns, isFalse);
    state.showFleet('web');
    await settle(tester);
    expect(find.widgetWithText(OutlinedButton, 'Dagster runs'), findsNothing);
    expect(find.widgetWithText(OutlinedButton, 'Pods'), findsNothing);

    await unmount(tester);
  });

  testWidgets('a failed Dagster read: one muted line with the error and the Open link, nothing else; Show all stays the pods', (tester) async {
    final (ConsoleState state, List<Uri> opened) = await pumpMl(tester, json: liveEstateWithMlJson(ml: {'uiUrl': 'https://ml.quantlay.world', 'readAt': 1790924040.0, 'error': 'GraphQL read failed: connection refused', 'runs': <Object>[]}));
    expect(find.text('ML WORKSPACE · DAGSTER'), findsOneWidget);
    final Finder line = find.text('Dagster not read · GraphQL read failed: connection refused');
    expect(line, findsOneWidget);
    expect(colorOf(tester, line), EstateColors.light.mutedInk);
    for (final gone in ['LOCATIONS', 'POOLS', 'RUNS', 'SCHEDULES', 'No runs yet', 'No code locations read']) {
      expect(find.text(gone), findsNothing);
    }
    expect(find.textContaining('ASSETS ·'), findsNothing);
    await tapVisible(tester, find.text('Open in Dagster ↗'));
    expect(opened.single.toString(), 'https://ml.quantlay.world');
    // No runs to list: "Show all" waits for the pods, as on any node.
    expect(find.text('Show all'), findsNothing);
    state.showFleet(state.sel, runs: true);
    await settle(tester);
    expect(find.text('DAGSTER NOT READ · GraphQL read failed: connection refused'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Pods'), findsOneWidget);
    await unmount(tester);
  });

  group('the ?sel= permalink', () {
    test('reads sel from the query or from a query in the fragment', () {
      expect(ConsoleState.permalinkSel(Uri.parse('https://lab.quantlay.world/estate/?sel=k8s:ml/dagster-dagster-webserver')), 'k8s:ml/dagster-dagster-webserver');
      expect(ConsoleState.permalinkSel(Uri.parse('https://lab.quantlay.world/estate/?sel=k8s%3Aml%2Fquantmodel-lab&lens=errors')), 'k8s:ml/quantmodel-lab');
      expect(ConsoleState.permalinkSel(Uri.parse('https://lab.quantlay.world/estate/#/?sel=node:spark2')), 'node:spark2');
      expect(ConsoleState.permalinkSel(Uri.parse('https://lab.quantlay.world/estate/?sel=')), isNull);
      expect(ConsoleState.permalinkSel(Uri.parse('https://lab.quantlay.world/estate/')), isNull);
      expect(ConsoleState.permalinkSel(Uri.parse('https://lab.quantlay.world/estate/#top')), isNull);
    });

    test('selects the node the page URL names once, when the first live estate arrives', () {
      addTearDown(() => EstateData.current = Estate.fixtures);
      final ConsoleState state = ConsoleState(reducedMotion: true, initialUri: Uri.parse('https://lab.quantlay.world/estate/?sel=k8s:ml/dagster-dagster-webserver'));
      addTearDown(state.dispose);
      expect(state.sel, 'api');
      expect(state.briefing, isTrue);
      state.applyLive(Estate.fromJson(liveEstateWithMlJson()));
      expect(state.sel, 'k8s:ml/dagster-dagster-webserver');
      expect(state.briefing, isFalse);
      expect(state.view, ConsoleView.estate);
      expect(state.etab, EstateTab.now);
      // Once: the reader's own selection survives the next polls.
      state.select('web');
      state.applyLive(Estate.fromJson(liveEstateWithMlJson()));
      expect(state.sel, 'web');
    });

    test('a brief row reaches a workload whose id carries colons, and the tab after it', () {
      addTearDown(() => EstateData.current = Estate.fixtures);
      final ConsoleState state = ConsoleState(reducedMotion: true, initialUri: Uri.parse('https://lab.quantlay.world/estate/'));
      addTearDown(state.dispose);
      state.applyLive(Estate.fromJson(liveEstateWithMlJson()));
      state.go('estate:k8s:ml/dagster-dagster-webserver');
      expect(state.sel, 'k8s:ml/dagster-dagster-webserver');
      expect(state.etab, EstateTab.now);
      state.go('estate:k8s:ml/dagster-daemon:slo');
      expect(state.sel, 'k8s:ml/dagster-daemon');
      expect(state.etab, EstateTab.slo);
      state.go('estate:k8s:ml/no-such-workload');
      expect(state.sel, 'k8s:ml/dagster-daemon');   // unknown target: the selection stays
    });

    test('a cluster node by id or name, a map node by name; an unknown node or none changes nothing', () {
      addTearDown(() => EstateData.current = Estate.fixtures);
      String selFor(String url) {
        final ConsoleState state = ConsoleState(reducedMotion: true, initialUri: Uri.parse(url));
        state.applyLive(Estate.fromJson(liveEstateWithMlJson()));
        final String sel = state.sel;
        final bool briefing = state.briefing;
        state.dispose();
        return '$sel${briefing ? ' (brief open)' : ''}';
      }

      expect(selFor('https://lab.quantlay.world/estate/?sel=node:spark2'), 'node:spark2');
      expect(selFor('https://lab.quantlay.world/estate/?sel=spark3'), 'node:spark3');
      expect(selFor('https://lab.quantlay.world/estate/?sel=quantlay-web'), 'web');
      expect(selFor('https://lab.quantlay.world/estate/#/?sel=k8s:ml/dagster-daemon'), 'k8s:ml/dagster-daemon');
      expect(selFor('https://lab.quantlay.world/estate/?sel=k8s:ml/gone'), 'edge (brief open)');
      expect(selFor('https://lab.quantlay.world/estate/'), 'edge (brief open)');
    });

    testWidgets('a shared link opens the console on that node with its ML section', (tester) async {
      EstateData.current = Estate.fromJson(liveEstateJson());
      await pumpConsole(tester, const EstateApp());
      final ConsoleState state = stateOf(tester);
      expect(find.text('Got it · open the console'), findsOneWidget);
      state.initialUri = Uri.parse('https://lab.quantlay.world/estate/?sel=k8s:ml/dagster-dagster-webserver');
      state.applyLive(Estate.fromJson(liveEstateWithMlJson()));
      await settle(tester);
      expect(find.text('Got it · open the console'), findsNothing);
      expect(state.selectedNode?.name, 'dagster-dagster-webserver');
      expect(inPanel(find.text('dagster-dagster-webserver')), findsOneWidget);
      expect(find.text('ML WORKSPACE · DAGSTER'), findsOneWidget);
      expect(state.permalink, endsWith('&sel=dagster-dagster-webserver'));
      await unmount(tester);
    });
  });
}
