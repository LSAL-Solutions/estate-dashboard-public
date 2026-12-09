import 'package:estate_dashboard/console/console_state.dart';
import 'package:estate_dashboard/console/model/estate_data.dart';
import 'package:estate_dashboard/console/overlays/table_view.dart';
import 'package:estate_dashboard/console/panels/estate_panel.dart';
import 'package:estate_dashboard/console/panels/lake_section.dart';
import 'package:estate_dashboard/main.dart';
import 'package:estate_dashboard/theme/estate_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

ConsoleState stateOf(WidgetTester tester) => tester.widget<ConsoleScope2>(find.byType(ConsoleScope2)).notifier!;

/// The selection card on the right.
Finder inPanel(Finder f) => find.descendant(of: find.byType(EstatePanel), matching: f);

/// The lake section on the Now tab.
Finder inLake(Finder f) => find.descendant(of: find.byType(LakeSection), matching: f);

/// The table in the middle.
Finder inTable(Finder f) => find.descendant(of: find.byType(TableView), matching: f);

/// The read every relative time counts from (09:15Z).
const double readAt = 1790932500.0;

/// The console on the live estate with the data lake ([json], else the rich fixture), the brief
/// closed, [node] selected, and every link captured instead of opened.
Future<(ConsoleState, List<Uri>)> pumpLake(WidgetTester tester, {Map<String, dynamic>? json, String node = 'k8s:datalake/garage'}) async {
  EstateData.current = Estate.fromJson(json ?? liveEstateWithLakeJson(lake: lakeRichJson()));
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

/// The lake section's data bars, top to bottom.
List<LinearProgressIndicator> bars(WidgetTester tester) => tester.widgetList<LinearProgressIndicator>(inLake(find.byType(LinearProgressIndicator))).toList();

void main() {
  setUpAll(noRuntimeFonts);

  group('the lake block', () {
    test('parses the live values; absent is null; keys of the wrong shape read as absent', () {
      final LakeWorkspace lake = Estate.fromJson(liveEstateWithLakeJson()).lake!;
      expect(lake.readAt, readAt);
      expect(lake.failed, isFalse);
      expect(lake.version, 'v2.4.1');

      // Health: the line, the status, every count for the tooltip.
      final LakeHealth health = lake.health!;
      expect(health.healthy, isTrue);
      expect(health.line, 'healthy · 2/2 nodes · 256/256 partitions');
      expect(health.detailWords, '2/2 nodes · 256/256 partitions');
      expect(health.countsWords, '2 known · 2 connected · 2 storing (2 up) · 256 partitions · 256 with a write quorum · 256 with every replica up');

      // Nodes: zone, up, the data disk's free share and words (decimal units), the tooltip.
      expect(lake.nodes.map((n) => n.label), ['garage-0 · spark1', 'garage-1 · spark3']);
      expect(lake.nodes.map((n) => n.upWord), ['UP', 'UP']);
      expect(lake.nodes.map((n) => n.dataWords), ['1.0 TB free of 4.0 TB', '1.4 TB free of 4.1 TB']);
      expect(lake.nodes.map((n) => n.dataFree!.toStringAsFixed(3)), ['0.256', '0.351']);
      expect(lake.nodes.any((n) => n.dataLow || n.down), isFalse);
      expect(lake.nodes.map((n) => n.lastSeenWords), [null, null]);
      expect(lake.nodes[0].capacity, 50000000000);
      expect(lake.nodes[0].tooltip, 'garage-0 · spark1 · v2.4.1 · layout capacity 50.0 GB · metadata 1.0 TB free of 4.0 TB');

      // Buckets: all five empty, never written, each with its grants; created read from an ISO stamp.
      expect(lake.buckets.map((b) => b.name), ['bronze', 'silver-lab', 'silver-prod', 'gold-lab', 'gold-prod']);
      expect(lake.buckets.every((b) => b.empty && b.lastWrite == null && b.prefixes.isEmpty && b.unfinishedUploads == 0), isTrue);
      expect(lake.buckets.map((b) => b.sizeWords).toSet(), {'empty'});
      expect(lake.bucketsCaption, 'BUCKETS · 5 · ALL EMPTY');
      expect(lake.buckets.map((b) => b.grantsWords), [
        'sources-poller rw · ml-lab r · ml-prod r · host-transitional r · console-reader r',
        'ml-lab rw · console-reader r',
        'ml-prod rw · console-reader r',
        'ml-lab rw · console-reader r',
        'ml-prod rw · console-reader r',
      ]);
      expect(lake.buckets.first.created, DateTime.utc(2026, 10, 2, 8, 36).millisecondsSinceEpoch / 1000);
      expect(lake.buckets.first.tooltip, startsWith('bronze · created 2026-10-0'));
      expect(lake.prefixesByWrite, isEmpty);
      expect(lake.objects, 0);

      // No pollers yet; the endpoints.
      expect(lake.pollers, isEmpty);
      expect(lake.pollersCaption, 'POLLERS');
      final LakeEndpoints endpoints = lake.endpoints!;
      expect(endpoints.inCluster, 'http://s3.datalake.svc.cluster.local');
      expect(endpoints.region, 'garage');
      expect(endpoints.lan, ['http://10.10.12.1:31900', 'http://10.10.13.2:31900']);
      expect(endpoints.lanTransitional, isTrue);

      // Absent or not an object: nothing lake.
      expect(Estate.fromJson(liveEstateJson()).lake, isNull);
      expect(Estate.fromJson(liveEstateWithLakeJson(withLake: false)).lake, isNull);
      expect(LakeWorkspace.fromJson('nope'), isNull);
      expect(EstateData.lake, isNull);
      final LakeWorkspace bare = LakeWorkspace.fromJson(<String, dynamic>{})!;
      expect(bare.failed, isFalse);
      expect(bare.health, isNull);
      expect(bare.nodes, isEmpty);
      expect(bare.endpoints, isNull);
      expect(bare.version, isNull);
      expect(bare.bucketsCaption, 'BUCKETS');
      final LakeWorkspace odd = LakeWorkspace.fromJson({
        'readAt': '1790932500',
        'error': '',
        'health': 'ok',
        'nodes': 'two',
        'buckets': [
          {'name': 'b', 'objects': '12', 'grants': 'all', 'prefixes': [{'prefix': 'p/', 'lastModified': '2026-10-02T09:00:00Z'}]},
        ],
        'pollers': [{'name': 'x', 'active': [{}, {}], 'lastJob': 'none'}],
        'endpoints': {'lan': 'http://10.10.12.1:31900'},
      })!;
      expect(odd.readAt, readAt);
      expect(odd.failed, isFalse);
      expect(odd.health, isNull);
      expect(odd.nodes, isEmpty);
      expect(odd.buckets.single.objects, 12);
      expect(odd.buckets.single.grants, isEmpty);
      expect(odd.buckets.single.prefixes.single.lastModified, DateTime.utc(2026, 10, 2, 9).millisecondsSinceEpoch / 1000);
      expect(odd.pollers.single.active, 2);
      expect(odd.pollers.single.lastJob, isNull);
      expect(odd.pollers.single.scheduleWords, '—');
      expect(odd.endpoints!.lan, ['http://10.10.12.1:31900']);
      expect(odd.endpoints!.lanTransitional, isFalse);
      expect(LakeWorkspace.fromJson({'error': 'admin API: 403 Forbidden'})!.failed, isTrue);
    });

    test('the rich lake: prefixes newest first, the table\'s order, the pollers', () {
      final LakeWorkspace lake = Estate.fromJson(liveEstateWithLakeJson(lake: lakeRichJson())).lake!;
      final LakeBucket bronze = lake.buckets.first;
      expect(bronze.sizeWords, '250 obj · 968 MB');
      expect(lake.ageWords(bronze.lastWrite), '4m ago');
      expect(lake.bucketsCaption, 'BUCKETS · 5 · 250 OBJ · 968 MB');
      // The service's order is the listing's; the newest write leads.
      expect(bronze.prefixes.map((p) => p.prefix), ['nflverse/snapshots/', 'odds/2026/']);
      expect(bronze.prefixesByWrite.map((p) => p.prefix), ['odds/2026/', 'nflverse/snapshots/']);
      expect(bronze.prefixesByWrite.map((p) => p.sizeWords), ['240 obj · 18 MB', '10 obj · 950 MB']);
      expect(bronze.prefixesByWrite.map((p) => lake.ageWords(p.lastModified)), ['4m ago', '2h 3m ago']);
      expect(lake.prefixesByWrite.map((e) => '${e.$1.name}/${e.$2.prefix}'), ['bronze/odds/2026/', 'bronze/nflverse/snapshots/']);

      final [LakePoller odds, LakePoller mirror] = lake.pollers;
      expect(odds.label, 'odds');
      expect(odds.scheduleWords, 'every 10 min');
      expect(odds.lastJob!.name, 'odds-29848870');
      expect(odds.lastJob!.statusKind, 'ok');
      expect(odds.lastJob!.durationWords, '12.0 s');
      expect(lake.ageWords(odds.lastSuccessAt), '4m ago');
      expect(odds.failing, isFalse);
      expect(odds.late, isFalse);
      expect(mirror.scheduleWords, '20 7 * * *');
      expect(mirror.lastJob!.statusKind, 'failed');
      expect(mirror.failing, isTrue);
      expect(mirror.lastSuccessAt, isNull);
      expect(lake.pollersCaption, 'POLLERS · 1 FAILED');
    });

    test('words: bytes in decimal units, counts, schedules, job states, grants, health, a node down; the lake\'s nodes on the map', () {
      expect([null, 0, 512, 1500, 18000000, 968000000, 1.2e9, 50e9, 1032887017472, 4031871553536].map(bytesWords), ['—', '0 B', '512 B', '1.5 kB', '18 MB', '968 MB', '1.2 GB', '50.0 GB', '1.0 TB', '4.0 TB']);
      expect([null, 0, 340, 9999, 12345, 456789, 1234567].map(countWords), ['—', '0', '340', '9999', '12.3k', '457k', '1.2M']);
      expect(
        ['*/10 * * * *', '*/1 * * * *', '  */5   * * * * ', '0 */6 * * *', '20 7 * * *', '*/10 * * * 1', '*/0 * * * *', '@hourly', '', null].map(LakePoller.scheduleWordsOf),
        ['every 10 min', 'every minute', 'every 5 min', '0 */6 * * *', '20 7 * * *', '*/10 * * * 1', '*/0 * * * *', '@hourly', '—', '—'],
      );
      expect(['SUCCEEDED', 'FAILED', 'RUNNING', 'succeeded', 'PENDING', ''].map((s) => LakeJob.fromJson({'name': 'j', 'status': s})!.statusKind), ['ok', 'failed', 'running', 'ok', 'unknown', 'unknown']);
      expect(LakeJob.fromJson(null), isNull);
      expect(const LakeGrant(key: 'admin', read: true, write: true, owner: true).words, 'admin rwo');
      expect(const LakeGrant(key: 'nobody').rights, '—');
      expect(const LakePrefix(prefix: 'pff/', objects: 12000, truncated: true).objectsCount, '12.0k+');
      expect(const LakePrefix(prefix: 'x/').sizeWords, '— obj · —');
      expect(const LakePoller(name: 'weather', namespace: 'sources').label, 'weather · sources');

      final LakeHealth degraded = LakeHealth.fromJson({'status': 'Degraded', 'storageNodes': 3, 'storageNodesUp': 2, 'partitions': 256, 'partitionsQuorum': 256, 'partitionsAllOk': 170})!;
      expect(degraded.healthy, isFalse);
      expect(degraded.line, 'degraded · 2/3 nodes · 256/256 partitions · 170/256 all replicas up');
      final LakeHealth unavailable = LakeHealth.fromJson({'status': 'unavailable', 'knownNodes': 2, 'connectedNodes': 1, 'partitions': 256, 'partitionsQuorum': 0, 'partitionsAllOk': 0})!;
      expect(unavailable.line, 'unavailable · 1/2 nodes · 0/256 partitions');
      expect(LakeHealth.fromJson(<String, dynamic>{})!.line, 'not read');

      final LakeNode down = LakeNode.fromJson({'hostname': 'garage-1', 'zone': 'spark3', 'isUp': false, 'lastSeenSecsAgo': 300, 'dataAvailable': 2e11, 'dataTotal': 4e12});
      expect(down.upWord, 'DOWN');
      expect(down.lastSeenWords, 'last seen 5m ago');
      expect(down.dataWords, '200.0 GB free of 4.0 TB');
      expect(down.dataLow, isTrue);
      final LakeNode unread = LakeNode.fromJson({'hostname': 'garage-2'});
      expect((unread.upWord, unread.dataWords, unread.dataFree, unread.dataLow), ('NOT READ', 'data not read', null, false));

      // The nodes of the lake: the ns:datalake group or a k8s:datalake/ id; the board's adls-lake is not one.
      final Estate e = Estate.fromJson(liveEstateWithLakeJson());
      expect([for (final n in e.nodes) if (n.inLakeNamespace) n.id], ['k8s:datalake/garage', 'k8s:datalake/odds', 'k8s:datalake/nflverse-mirror']);
      expect(ServiceNode.fromJson({'id': 'k8s:datalake/x', 'group': 'host:spark1'}).inLakeNamespace, isTrue);
      expect(ServiceNode.fromJson({'id': 'ns:datalake', 'group': 'ns:datalake'}).inLakeNamespace, isTrue);
      expect(ServiceNode.fromJson({'id': 'k8s:datalakes/x', 'group': 'ns:datalakes'}).inLakeNamespace, isFalse);
      expect(Estate.fixtures.nodes.where((n) => n.inLakeNamespace), isEmpty);
      // The Garage StatefulSet's headline and the pollers' CRONJOB captions come down like any node's.
      final ServiceNode garage = e.nodes.firstWhere((n) => n.id == 'k8s:datalake/garage');
      expect(garage.caption, 'STATEFULSET');
      expect(garage.reading.headline, ('stored', '1.2 GB · 340 obj'));
      final ServiceNode odds = e.nodes.firstWhere((n) => n.id == 'k8s:datalake/odds');
      expect(odds.caption, 'CRONJOB');
      expect(odds.reading.headline, ('last run', '4m ago'));
      expect(e.nodes.firstWhere((n) => n.id == 'k8s:datalake/nflverse-mirror').alerts, [('POLLER FAILED · NFLVERSE-MIRROR', 'nflverse-mirror failed its last run (nflverse-mirror-29848760)')]);
      expect(ServiceNode.fromJson({'id': 'k8s:x/y', 'kind': 'cronjob'}).caption, 'CRONJOB');
    });
  });

  testWidgets('a datalake node: DATA LAKE · GARAGE above the readings with the live values; a node elsewhere and an estate without the block show none', (tester) async {
    final (ConsoleState state, _) = await pumpLake(tester, json: liveEstateWithLakeJson());
    final ColorScheme scheme = Theme.of(tester.element(find.byType(EstatePanel))).colorScheme;

    expect(inPanel(find.text('DATA LAKE · GARAGE')), findsOneWidget);
    expect(inLake(find.text('Garage v2.4.1 · read ${clockWords(readAt)}')), findsOneWidget);
    // Above the generic readings, which stay.
    expect(tester.getTopLeft(find.text('ENDPOINTS')).dy, lessThan(tester.getTopLeft(find.text('THROUGHPUT')).dy));
    expect(tester.getTopLeft(find.text('DATA LAKE · GARAGE')).dy, lessThan(tester.getTopLeft(find.text('HEALTH')).dy));
    expect(find.text('UPSTREAM · DOWNSTREAM'), findsOneWidget);

    // HEALTH: the status word in the ink while healthy; every count in the tooltip.
    expect(colorOf(tester, find.text('healthy')), scheme.onSurface);
    expect(find.text(' · 2/2 nodes · 256/256 partitions'), findsOneWidget);
    expect(find.byTooltip('2 known · 2 connected · 2 storing (2 up) · 256 partitions · 256 with a write quorum · 256 with every replica up'), findsOneWidget);

    // NODES: zone, UP in the ink, the data disk as words and as the node strip's bar (free share).
    expect(find.text('NODES'), findsOneWidget);
    expect(find.text('garage-0 · spark1'), findsOneWidget);
    expect(find.text('garage-1 · spark3'), findsOneWidget);
    expect(find.text('UP'), findsNWidgets(2));
    expect(colorOf(tester, find.text('UP').first), scheme.onSurface);
    expect(find.text('1.0 TB free of 4.0 TB'), findsOneWidget);
    expect(find.text('1.4 TB free of 4.1 TB'), findsOneWidget);
    expect(bars(tester).map((b) => b.value!.toStringAsFixed(3)), ['0.256', '0.351']);
    expect(bars(tester).map((b) => b.color), [scheme.onSurface, scheme.onSurface]);
    expect(bars(tester).map((b) => b.minHeight), [6, 6]);
    expect(find.byTooltip('garage-1 · spark3 · v2.4.1 · layout capacity 50.0 GB · metadata 1.4 TB free of 4.1 TB'), findsOneWidget);

    // BUCKETS: all five empty, never written, each with its grants in the house caption style.
    expect(find.text('BUCKETS · 5 · ALL EMPTY'), findsOneWidget);
    for (final name in ['bronze', 'silver-lab', 'silver-prod', 'gold-lab', 'gold-prod']) {
      expect(inLake(find.text(name)), findsOneWidget);
    }
    expect(find.text('empty · no writes yet'), findsNWidgets(5));
    final Finder grants = find.text('sources-poller rw · ml-lab r · ml-prod r · host-transitional r · console-reader r');
    expect(grants, findsOneWidget);
    expect(tester.widget<Text>(grants).style, Theme.of(tester.element(grants)).textTheme.labelSmall);
    expect(find.text('ml-lab rw · console-reader r'), findsNWidgets(2));
    expect(find.text('ml-prod rw · console-reader r'), findsNWidgets(2));

    // POLLERS: none yet, muted.
    expect(find.text('POLLERS'), findsOneWidget);
    expect(colorOf(tester, find.text('No pollers yet')), EstateColors.light.mutedInk);

    // ENDPOINTS: the in-cluster URL, the LAN ones under one TRANSITIONAL chip, the region.
    expect(find.text('http://s3.datalake.svc.cluster.local'), findsOneWidget);
    expect(find.text('http://10.10.12.1:31900'), findsOneWidget);
    expect(find.text('http://10.10.13.2:31900'), findsOneWidget);
    expect(inLake(find.widgetWithText(Chip, 'TRANSITIONAL')), findsOneWidget);
    expect(colorOf(tester, find.text('TRANSITIONAL')), scheme.onSurfaceVariant);
    expect(inLake(find.text('garage')), findsOneWidget);

    // Every datalake node carries it, on the Now tab only.
    state.select('k8s:datalake/odds');
    await settle(tester);
    expect(find.text('DATA LAKE · GARAGE'), findsOneWidget);
    state.setTab(EstateTab.slo);
    await settle(tester);
    expect(find.text('DATA LAKE · GARAGE'), findsNothing);
    state.setTab(EstateTab.now);

    // A node outside ns datalake: none of it; its Now tab is as before.
    state.select('web');
    await settle(tester);
    expect(find.byType(LakeSection), findsNothing);
    expect(find.text('THROUGHPUT'), findsOneWidget);

    // An estate without the block: a datalake node shows nothing lake, and no prefixes to list.
    state.select('k8s:datalake/garage');
    state.applyLive(Estate.fromJson(liveEstateWithLakeJson(withLake: false)));
    await settle(tester);
    expect(state.sel, 'k8s:datalake/garage');
    expect(find.byType(LakeSection), findsNothing);
    expect(find.text('THROUGHPUT'), findsOneWidget);
    expect(find.text('Show all'), findsNothing);

    await unmount(tester);
  });

  testWidgets('the rich lake: a bucket\'s prefixes newest first and indented, its grants under them, pollers SUCCEEDED and FAILED', (tester) async {
    await pumpLake(tester);
    final ColorScheme scheme = Theme.of(tester.element(find.byType(EstatePanel))).colorScheme;

    expect(find.text('BUCKETS · 5 · 250 OBJ · 968 MB'), findsOneWidget);
    expect(find.text('250 obj · 968 MB · 4m ago'), findsOneWidget);
    final Finder odds = find.text('odds/2026/'), snapshots = find.text('nflverse/snapshots/');
    expect(tester.getTopLeft(odds).dy, lessThan(tester.getTopLeft(snapshots).dy));
    expect(tester.getTopLeft(odds).dx, greaterThan(tester.getTopLeft(inLake(find.text('bronze'))).dx));
    expect(find.text('240 obj · 18 MB · 4m ago'), findsOneWidget);
    expect(find.text('10 obj · 950 MB · 2h 3m ago'), findsOneWidget);
    expect(find.byTooltip('bronze/odds/2026/ · 240 obj · 18 MB · last write ${clockWords(readAt - 240)}'), findsOneWidget);
    expect(find.textContaining(RegExp(r'^\+\d+ more$')), findsNothing);
    final Finder grants = find.text('sources-poller rw · ml-lab r · ml-prod r · host-transitional r · console-reader r');
    expect(tester.getTopLeft(grants).dy, greaterThan(tester.getTopLeft(snapshots).dy));
    expect(find.text('empty · no writes yet'), findsNWidgets(4));

    // POLLERS: the failed one counted in the caption; a chip per last Job in the runs' colours.
    expect(find.text('POLLERS · 1 FAILED'), findsOneWidget);
    expect(inLake(find.widgetWithText(Chip, 'SUCCEEDED')), findsOneWidget);
    expect(inLake(find.widgetWithText(Chip, 'FAILED')), findsOneWidget);
    expect(colorOf(tester, inLake(find.text('SUCCEEDED'))), scheme.onSurface);
    expect(colorOf(tester, inLake(find.text('FAILED'))), scheme.error);
    expect(find.text('every 10 min · last success 4m ago'), findsOneWidget);
    expect(find.text('20 7 * * * · no success yet'), findsOneWidget);
    expect(find.byTooltip('datalake/odds · cron */10 * * * * · last job odds-29848870 SUCCEEDED in 12.0 s · last scheduled ${clockWords(readAt - 300)}'), findsOneWidget);
    expect(find.byTooltip('datalake/nflverse-mirror · cron 20 7 * * * · last job nflverse-mirror-29848760 FAILED in 3.4 s · last scheduled ${clockWords(readAt - 6900)}'), findsOneWidget);
    expect(find.text('LATE'), findsNothing);
    expect(find.text('SUSPENDED'), findsNothing);
    expect(find.text('No pollers yet'), findsNothing);

    await unmount(tester);
  });

  testWidgets('a bucket lists its four newest prefixes, then +n more in the muted ink', (tester) async {
    final Map<String, dynamic> lake = lakeRichJson();
    final Map<String, dynamic> bronze = (lake['buckets'] as List).first as Map<String, dynamic>;
    bronze['prefixes'] = <Object?>[
      ...(bronze['prefixes'] as List),
      {'prefix': 'ngs/2026/', 'objects': 3, 'bytes': 2400000, 'lastModified': readAt - 60, 'truncated': false},
      {'prefix': 'pff/2026/', 'objects': 12000, 'bytes': 5e9, 'lastModified': readAt - 2 * 86400, 'truncated': true},
      {'prefix': 'ftn/2026/', 'objects': 7, 'bytes': 900, 'lastModified': readAt - 600, 'truncated': false},
      {'prefix': 'weather/', 'objects': 1, 'bytes': 2048, 'lastModified': null, 'truncated': false},
    ];
    await pumpLake(tester, json: liveEstateWithLakeJson(lake: lake));

    // The newest four, in order: ngs (1m), odds (4m), ftn (10m), nflverse (2h 3m).
    final List<double> tops = [for (final p in ['ngs/2026/', 'odds/2026/', 'ftn/2026/', 'nflverse/snapshots/']) tester.getTopLeft(find.text(p)).dy];
    expect([...tops]..sort(), tops);
    expect(find.text('3 obj · 2.4 MB · 1m ago'), findsOneWidget);
    expect(find.text('7 obj · 900 B · 10m ago'), findsOneWidget);
    // The older (pff, 2 days) and the never written (weather) are counted, not listed.
    expect(find.text('pff/2026/'), findsNothing);
    expect(find.text('weather/'), findsNothing);
    final Finder more = find.text('+2 more');
    expect(more, findsOneWidget);
    expect(colorOf(tester, more), EstateColors.light.mutedInk);
    expect(tester.getTopLeft(more).dy, greaterThan(tops.last));
    expect(tester.getTopLeft(more).dx, tester.getTopLeft(find.text('ngs/2026/')).dx);

    await unmount(tester);
  });

  testWidgets('an unhealthy lake: the status word in the error colour, a node DOWN with its last sighting, a data disk under a tenth free', (tester) async {
    final Map<String, dynamic> lake = lakeRichJson();
    lake['health'] = {'status': 'unavailable', 'knownNodes': 2, 'connectedNodes': 1, 'storageNodes': 2, 'storageNodesUp': 1, 'partitions': 256, 'partitionsQuorum': 0, 'partitionsAllOk': 0};
    final List<Map<String, dynamic>> nodes = (lake['nodes'] as List).cast<Map<String, dynamic>>();
    nodes[0]['dataAvailable'] = 300000000000;
    nodes[1]['isUp'] = false;
    nodes[1]['lastSeenSecsAgo'] = 300;
    final (ConsoleState state, _) = await pumpLake(tester, json: liveEstateWithLakeJson(lake: lake));
    final ColorScheme scheme = Theme.of(tester.element(find.byType(EstatePanel))).colorScheme;

    expect(colorOf(tester, find.text('unavailable')), scheme.error);
    expect(colorOf(tester, find.text(' · 1/2 nodes · 0/256 partitions')), scheme.onSurface);
    expect(colorOf(tester, find.text('DOWN')), scheme.error);
    expect(colorOf(tester, find.text('UP')), scheme.onSurface);
    expect(find.text('last seen 5m ago'), findsOneWidget);
    expect(tester.getCenter(find.text('last seen 5m ago')).dy, closeTo(tester.getCenter(find.text('garage-1 · spark3')).dy, 1));
    expect(find.text('300.0 GB free of 4.0 TB'), findsOneWidget);
    // The low disk's bar in the error colour; the down node's last bar in the outline.
    expect(bars(tester).map((b) => b.color), [scheme.error, scheme.outline]);

    // Degraded is not healthy either.
    lake['health'] = {'status': 'degraded', 'storageNodes': 2, 'storageNodesUp': 2, 'partitions': 256, 'partitionsQuorum': 256, 'partitionsAllOk': 128};
    state.applyLive(Estate.fromJson(liveEstateWithLakeJson(lake: lake)));
    await settle(tester);
    expect(colorOf(tester, find.text('degraded')), scheme.error);
    expect(find.text(' · 2/2 nodes · 256/256 partitions · 128/256 all replicas up'), findsOneWidget);

    // A health block without a status: the word muted; no health block: one muted line.
    lake['health'] = {'partitions': 256};
    state.applyLive(Estate.fromJson(liveEstateWithLakeJson(lake: lake)));
    await settle(tester);
    expect(colorOf(tester, find.text('not read')), EstateColors.light.mutedInk);
    lake.remove('health');
    state.applyLive(Estate.fromJson(liveEstateWithLakeJson(lake: lake)));
    await settle(tester);
    expect(colorOf(tester, find.text('Health not read')), EstateColors.light.mutedInk);

    await unmount(tester);
  });

  testWidgets('pollers: LATE in the tertiary role, SUSPENDED muted, a RUNNING Job, one never run, one outside the namespace', (tester) async {
    final Map<String, dynamic> lake = lakeRichJson();
    final List<Map<String, dynamic>> pollers = (lake['pollers'] as List).cast<Map<String, dynamic>>();
    pollers[0]['late'] = true;
    pollers[1]['suspended'] = true;
    lake['pollers'] = <Object?>[
      ...pollers,
      {
        'name': 'weather', 'namespace': 'sources', 'schedule': '*/1 * * * *', 'suspended': false, 'lastScheduleAt': readAt - 30, 'lastSuccessAt': null, 'active': 1,
        'lastJob': {'name': 'weather-29848875', 'status': 'RUNNING', 'startedAt': readAt - 25, 'finishedAt': null, 'durationS': null}, 'late': false,
      },
      {'name': 'pff', 'namespace': 'datalake', 'schedule': '0 6 * * 2', 'suspended': false, 'lastScheduleAt': null, 'lastSuccessAt': null, 'active': 0, 'lastJob': null, 'late': false},
    ];
    await pumpLake(tester, json: liveEstateWithLakeJson(lake: lake));
    final ColorScheme scheme = Theme.of(tester.element(find.byType(EstatePanel))).colorScheme;

    expect(find.text('POLLERS · 1 FAILED · 1 LATE · 1 SUSPENDED'), findsOneWidget);
    // LATE beside the odds poller's SUCCEEDED, SUSPENDED beside the mirror's FAILED.
    expect(inLake(find.widgetWithText(Chip, 'LATE')), findsOneWidget);
    expect(colorOf(tester, find.text('LATE')), scheme.tertiary);
    expect(tester.getCenter(find.text('LATE')).dy, closeTo(tester.getCenter(inLake(find.text('SUCCEEDED'))).dy, 1));
    expect(find.byTooltip('Late against its schedule · last scheduled 5m ago'), findsOneWidget);
    expect(inLake(find.widgetWithText(Chip, 'SUSPENDED')), findsOneWidget);
    expect(colorOf(tester, find.text('SUSPENDED')), scheme.onSurfaceVariant);
    expect(tester.getCenter(find.text('SUSPENDED')).dy, closeTo(tester.getCenter(inLake(find.text('FAILED'))).dy, 1));
    expect(find.byTooltip('Suspended: no new Jobs are scheduled'), findsOneWidget);
    // A Job running now: the tertiary chip, and how many run.
    expect(colorOf(tester, inLake(find.text('RUNNING'))), scheme.tertiary);
    expect(find.text('weather · sources'), findsOneWidget);
    expect(find.text('every minute · no success yet · 1 running'), findsOneWidget);
    // Never run: no chip, said in words.
    expect(find.text('0 6 * * 2 · no success yet · no runs yet'), findsOneWidget);
    // Three last Jobs, LATE and SUSPENDED, and the endpoints' TRANSITIONAL.
    expect(inLake(find.byType(Chip)).evaluate().length, 3 + 2 + 1);

    await unmount(tester);
  });

  testWidgets('nothing in the section is a link: a tap on a row opens nothing and moves nothing', (tester) async {
    final (ConsoleState state, List<Uri> opened) = await pumpLake(tester);
    for (final text in ['garage-0 · spark1', 'bronze', 'odds/2026/', 'odds', 'http://s3.datalake.svc.cluster.local', 'http://10.10.12.1:31900']) {
      await tapVisible(tester, inLake(find.text(text)));
    }
    expect(opened, isEmpty);
    expect(state.toast, isNull);
    expect(state.sel, 'k8s:datalake/garage');
    expect(state.showAs, ShowAs.map);
    expect(inLake(find.byWidgetPredicate((w) => w is Semantics && (w.properties.link ?? false))), findsNothing);
    await unmount(tester);
  });

  testWidgets('Show all on a datalake node: the prefixes table BUCKET · PREFIX · OBJECTS · SIZE · LAST WRITE, newest write first; Pods and back; a row opens nothing', (tester) async {
    final (ConsoleState state, List<Uri> opened) = await pumpLake(tester);
    expect(find.byTooltip('Every prefix in the lake, newest write first'), findsOneWidget);
    await tester.tap(find.text('Show all'));
    await settle(tester);
    expect(state.showAs, ShowAs.list);
    expect(state.fleet, 'k8s:datalake/garage');
    expect(state.fleetPrefixes, isTrue);
    expect(state.fleetRuns, isFalse);
    expect(find.text('LAKE PREFIXES · 2 IN 1 BUCKET · newest write first'), findsOneWidget);
    for (final column in ['BUCKET', 'PREFIX', 'OBJECTS', 'SIZE', 'LAST WRITE']) {
      expect(inTable(find.text(column)), findsOneWidget);
    }
    expect(inTable(find.text('bronze')), findsNWidgets(2));
    expect(tester.getTopLeft(inTable(find.text('odds/2026/'))).dy, lessThan(tester.getTopLeft(inTable(find.text('nflverse/snapshots/'))).dy));
    for (final cell in ['240', '18 MB', '${clockWords(readAt - 240)} · 4m ago', '10', '950 MB', '${clockWords(readAt - 7380)} · 2h 3m ago']) {
      expect(inTable(find.text(cell)), findsOneWidget);
    }
    // No prefix draws in the accent; a row takes no tap.
    final ColorScheme scheme = Theme.of(tester.element(find.byType(TableView))).colorScheme;
    expect(colorOf(tester, inTable(find.text('odds/2026/'))), scheme.onSurface);
    expect(tester.widget<InkWell>(find.ancestor(of: inTable(find.text('odds/2026/')), matching: find.byType(InkWell)).first).onTap, isNull);
    await tester.tap(inTable(find.text('odds/2026/')));
    await settle(tester);
    expect(opened, isEmpty);
    expect(state.fleetPrefixes, isTrue);
    expect(state.logs, isFalse);

    // The node's pods are one tap away, and the prefixes one tap back.
    await tester.tap(find.widgetWithText(OutlinedButton, 'Pods'));
    await settle(tester);
    expect(state.fleetPrefixes, isFalse);
    expect(find.text('PODS · READING…'), findsOneWidget);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Prefixes'));
    await settle(tester);
    expect(state.fleetPrefixes, isTrue);
    expect(find.text('LAKE PREFIXES · 2 IN 1 BUCKET · newest write first'), findsOneWidget);

    // The Runbook's READ step still opens the pods.
    state.setTab(EstateTab.runbook);
    await settle(tester);
    await tapVisible(tester, find.text('Show pods and events'));
    expect(state.fleetPrefixes, isFalse);

    // Back to every service; a node outside the lake keeps its pods table and no switch.
    await tester.tap(find.text('← All services'));
    await settle(tester);
    expect(state.fleet, isNull);
    expect(state.fleetPrefixes, isFalse);
    state.showFleet('web');
    await settle(tester);
    expect(find.widgetWithText(OutlinedButton, 'Prefixes'), findsNothing);
    expect(find.widgetWithText(OutlinedButton, 'Pods'), findsNothing);

    // The live values: no prefix yet. A listing cut at its cap says so.
    state.applyLive(Estate.fromJson(liveEstateWithLakeJson()));
    state.showFleet('k8s:datalake/garage', prefixes: true);
    await settle(tester);
    expect(find.text('LAKE PREFIXES · NONE YET · 5 BUCKETS'), findsOneWidget);
    final Map<String, dynamic> capped = lakeRichJson();
    ((((capped['buckets'] as List).first as Map)['prefixes'] as List).first as Map)['truncated'] = true;
    state.applyLive(Estate.fromJson(liveEstateWithLakeJson(lake: capped)));
    await settle(tester);
    expect(find.text('LAKE PREFIXES · 2 IN 1 BUCKET · newest write first · + = counted to the listing cap'), findsOneWidget);
    expect(inTable(find.text('10+')), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('a failed lake read: one muted line, nothing else; Show all stays the pods', (tester) async {
    final (ConsoleState state, _) = await pumpLake(tester, json: liveEstateWithLakeJson(lake: {'readAt': readAt, 'error': 'admin API: 403 Forbidden'}));
    expect(find.text('DATA LAKE · GARAGE'), findsOneWidget);
    final Finder line = find.text('Lake not read · admin API: 403 Forbidden');
    expect(line, findsOneWidget);
    expect(colorOf(tester, line), EstateColors.light.mutedInk);
    for (final gone in ['HEALTH', 'NODES', 'POLLERS', 'ENDPOINTS', 'Health not read', 'No nodes read', 'No buckets yet', 'No pollers yet']) {
      expect(find.text(gone), findsNothing);
    }
    expect(find.textContaining('BUCKETS'), findsNothing);
    expect(find.textContaining('read ${clockWords(readAt)}'), findsNothing);
    // No prefixes to list: "Show all" waits for the pods, as on any node.
    expect(find.text('Show all'), findsNothing);
    state.showFleet(state.sel, prefixes: true);
    await settle(tester);
    expect(find.text('LAKE NOT READ · admin API: 403 Forbidden'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Pods'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Prefixes'), findsNothing);
    await unmount(tester);
  });

  testWidgets('a CronJob node in any namespace: the caption reads CRONJOB, the card says its last run beside its detail', (tester) async {
    final Map<String, dynamic> json = liveEstateWithLakeJson(lake: lakeRichJson());
    json['nodes'] = <Object?>[
      ...(json['nodes'] as List),
      {
        'id': 'k8s:quantlay/snapshot-prune', 'name': 'snapshot-prune', 'type': 'CONTAINERS', 'group': 'ns:quantlay', 'vendor': 'cronjob · busybox', 'x': 540, 'y': 300, 'env': 'prod', 'owner': 'product',
        'path': 'K3S › NS · QUANTLAY › CRONJOB · SNAPSHOT-PRUNE', 'cost': 0.0, 'kind': 'CronJob', 'tier': 'app', 'status': 'OK', 'detail': '0 3 * * * · last success 6h 15m ago · SUCCEEDED', 'slo': null,
        'reading': {'thr': null, 'p99': null, 'err': null, 'sat': null, 'headline': {'label': 'last run', 'value': '6h 15m ago'}},
        'fleet': {'size': 0, 'what': 'cronjob pods', 'bad': 0}, 'workload': {'kind': 'cronjob', 'namespace': 'quantlay', 'name': 'snapshot-prune'}, 'pods': <Object>[],
      },
    ];
    final (ConsoleState state, _) = await pumpLake(tester, json: json, node: 'k8s:datalake/odds');

    expect(state.selectedNode!.caption, 'CRONJOB');
    expect(inPanel(find.text('odds')), findsWidgets);
    expect(inPanel(find.text('last run 4m ago')), findsOneWidget);
    expect(inPanel(find.text('every 10 min · last success 4m ago · SUCCEEDED')), findsOneWidget);
    expect(tester.getTopLeft(inPanel(find.text('last run 4m ago'))).dy, lessThan(tester.getTopLeft(inPanel(find.text('every 10 min · last success 4m ago · SUCCEEDED'))).dy));
    expect(find.byType(LakeSection), findsOneWidget);

    // Outside the lake: the same card, no lake section.
    state.select('k8s:quantlay/snapshot-prune');
    await settle(tester);
    expect(state.selectedNode!.caption, 'CRONJOB');
    expect(inPanel(find.text('last run 6h 15m ago')), findsOneWidget);
    expect(inPanel(find.text('0 3 * * * · last success 6h 15m ago · SUCCEEDED')), findsOneWidget);
    expect(find.byType(LakeSection), findsNothing);

    // A StatefulSet's headline stays on the map: no such line on its card.
    state.select('k8s:datalake/garage');
    await settle(tester);
    expect(inPanel(find.textContaining('stored ')), findsNothing);
    expect(inPanel(find.text('restarts 0 · spark1')), findsOneWidget);

    await unmount(tester);
  });
}
