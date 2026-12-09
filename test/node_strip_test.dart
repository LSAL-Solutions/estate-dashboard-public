import 'package:estate_dashboard/console/console_state.dart';
import 'package:estate_dashboard/console/live/live_map.dart';
import 'package:estate_dashboard/console/model/estate_data.dart';
import 'package:estate_dashboard/console/rails/estate_toolbar.dart';
import 'package:estate_dashboard/console/views/estate_live.dart';
import 'package:estate_dashboard/console/widgets/floating_toolbar.dart';
import 'package:estate_dashboard/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

ConsoleState stateOf(WidgetTester tester) => tester.widget<ConsoleScope2>(find.byType(ConsoleScope2)).notifier!;

void main() {
  setUpAll(noRuntimeFonts);

  testWidgets('live: a card per cluster node under the map; a card opens the node in the pane and dims the map; its pods one tap away; a node alert reaches it', (tester) async {
    EstateData.current = Estate.fromJson(liveEstateJson());
    await pumpConsole(tester, const EstateApp());
    final ConsoleState state = stateOf(tester);
    state.go(null);
    await settle(tester);
    // the brief closed on an estate with alerts: the analyst opened on the first; close it
    state.closeAnalyst();
    await settle(tester, frames: 8);

    // One card per k8s.nodeOrder: the name, the address, the arm or the taint's word, memory and
    // disk as bars with their words, the roles, pods and CPU.
    Finder card(String text) => find.descendant(of: find.byType(NodeTerrain), matching: find.text(text));
    expect(find.byType(NodeTerrain), findsOneWidget);
    for (final n in ['spark1', 'spark2', 'spark3']) {
      expect(card(n), findsOneWidget);
    }
    expect(card('10.10.12.1'), findsOneWidget);
    expect(card('GPU · omni'), findsOneWidget);
    expect(card('GPU · lightning'), findsOneWidget);
    expect(card('No workloads'), findsOneWidget);
    expect(card('85 of 121 GB'), findsOneWidget);
    expect(card('1.8 of 3.6 TB'), findsOneWidget);
    expect(find.descendant(of: find.byType(NodeTerrain), matching: find.textContaining('voter only')), findsOneWidget);
    expect(find.descendant(of: find.byType(NodeTerrain), matching: find.textContaining('16 pods')), findsOneWidget);
    // The three node alerts and the cluster node's own count on the chip.
    expect(find.text('3 ALERTS'), findsOneWidget);

    // A short window: the toolbar stays in the map's room, shrunk to fit, clear of the cards.
    tester.view.physicalSize = const Size(1600, 600);
    await settle(tester, frames: 6);
    expect(tester.getRect(find.byType(EstateToolbar)).bottom, lessThanOrEqualTo(tester.getRect(find.byType(NodeTerrain)).top));
    expect(tester.getRect(find.byType(EstateToolbar)).height, lessThan(tester.getSize(find.byType(FloatingToolbar)).height));
    tester.view.physicalSize = const Size(1440, 900);
    await settle(tester, frames: 6);
    expect(tester.getRect(find.byType(EstateToolbar)).bottom, lessThanOrEqualTo(tester.getRect(find.byType(NodeTerrain)).top));

    // Tap spark1: the selection is the node and the pane shows its identity card; the map dims
    // every workload without a pod on spark1.
    await tester.tap(card('spark1'));
    await settle(tester);
    expect(state.sel, 'node:spark1');
    expect(state.nodePane, isTrue);
    expect(state.selectedK8sNode?.name, 'spark1');
    expect(find.text('NODE · CONTROL PLANE · ARM OMNI'), findsOneWidget);
    expect(find.text('10.10.12.1 · v1.33.4+k3s1'), findsOneWidget);
    expect(find.text('Ready · 14 pods running · control-plane, etcd'), findsOneWidget);
    expect(find.text('MEMORY AVAILABLE'), findsOneWidget);
    expect(find.text('36 GiB'), findsOneWidget);
    expect(find.text('of 121 GiB · 12 GiB requested'), findsOneWidget);
    expect(find.text('No actions on a node: cordon and drain are not wired to the operator.'), findsOneWidget);
    expect(dimsNode(state, EstateData.node('web')), isFalse);
    expect(dimsNode(state, EstateData.node('cf')), isFalse);
    expect(dimsNode(state, EstateData.node('dns')), isFalse);
    expect(dimsNode(state, EstateData.node('etcd')), isTrue);
    expect(dimsNode(state, EstateData.node('edge')), isTrue);
    expect(state.permalink, endsWith('&sel=node:spark1'));

    // The pods table for the node: every workload's pods on spark1; a row opens its workload.
    await tester.tap(find.text('Show pods · 3'));
    await settle(tester);
    expect(find.textContaining('PODS ON SPARK1 · 3 · 0 not ready'), findsOneWidget);
    for (final column in ['POD', 'WORKLOAD', 'READY', 'RESTARTS', 'NAMESPACE']) {
      expect(find.text(column), findsOneWidget);
    }
    expect(find.text('quantlay-web-7d9f8b6c4-q7m2p'), findsOneWidget);
    expect(find.text('coredns-5f6a7b8c9-aaaaa'), findsOneWidget);
    expect(find.text('quantlay-web-7d9f8b6c4-x2k9z'), findsNothing);
    await tester.tap(find.text('quantlay-web-7d9f8b6c4-q7m2p'));
    await settle(tester);
    expect(state.sel, 'web');
    expect(state.nodePane, isTrue);
    expect(state.showAs, ShowAs.map);
    expect(state.fleet, isNull);
    expect(dimsNode(state, EstateData.node('etcd')), isFalse);

    // spark2 (voter only, tainted) by its card: the taint and the arm-less kicker.
    await tester.tap(card('spark2'));
    await settle(tester);
    expect(find.text('NODE · VOTER ONLY'), findsOneWidget);
    expect(find.text('quantlay.world/no-workloads · NoSchedule'), findsOneWidget);
    expect(find.text('Show pods · 1'), findsOneWidget);
    expect(dimsNode(state, EstateData.node('web')), isTrue);
    expect(dimsNode(state, EstateData.node('dns')), isFalse);

    // The alert whose node is node:spark3 links to its card: a brief row reaches it in the pane,
    // the panel carries the alert box, the conditions say MEMORY PRESSURE, the disk was not read.
    state.go('estate:node:spark3');
    await settle(tester);
    expect(state.sel, 'node:spark3');
    expect(state.nodePane, isTrue);
    expect(find.text('MEMORY PRESSURE · SPARK3'), findsOneWidget);
    expect(find.text('spark3 reports memory pressure'), findsOneWidget);
    expect(find.text('not read'), findsWidgets);
    expect(find.text('policy · degraded'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Acknowledge'), findsOneWidget);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Silence 1h'));
    await settle(tester);
    expect(find.text('MEMORY PRESSURE · SPARK3'), findsNothing);
    expect(find.text('2 ALERTS'), findsOneWidget);

    // On the map: a tap on the web cell selects it; a second tap opens its pod.
    await tester.tap(find.byKey(const ValueKey('hit:web')));
    await settle(tester);
    expect(state.sel, 'web');
    expect(state.zoom, EstateZoom.cluster);
    await tester.tap(find.byKey(const ValueKey('hit:web')));
    await settle(tester, frames: 6);
    expect(state.zoom, EstateZoom.pod);
    expect(state.zoomNode, 'web');

    await unmount(tester);
  });

  test('a cluster node alert can lead: the summary names the node and the chip jumps to it', () {
    final Map<String, dynamic> j = liveEstateJson();
    j['alerts'] = [
      {'node': 'node:spark3', 'chip': 'MEMORY PRESSURE · SPARK3', 'sentence': 'spark3 reports memory pressure'},
    ];
    final ConsoleState state = ConsoleState(reducedMotion: true);
    addTearDown(state.dispose);
    addTearDown(() => EstateData.current = Estate.fixtures);
    state.applyLive(Estate.fromJson(j));
    expect(state.alertCount, 1);
    expect(state.alertChip, '1 ALERT');
    expect(state.leadAlert?.id, 'node:spark3');
    expect(state.summary, 'spark3: spark3 reports memory pressure.');
    state.jumpAlert();
    expect(state.sel, 'node:spark3');
    expect(state.selectedNode, isNull);
    // A map node's alert in the list leads before a node's, in the service's order.
    j['alerts'] = [
      {'node': 'node:spark3', 'chip': 'MEMORY PRESSURE · SPARK3', 'sentence': 'spark3 reports memory pressure'},
      {'node': 'etcd', 'chip': '1 SCRAPE TARGET DOWN', 'sentence': 'Prometheus cannot reach 1 of 9 targets'},
    ];
    state.applyLive(Estate.fromJson(j));
    expect(state.alertCount, 2);
    expect(state.leadAlert?.id, 'node:spark3');
    expect(state.summary, 'spark3: spark3 reports memory pressure. 1 more alert.');
    // The selection survives a poll that still has the node, and falls back when it is gone.
    expect(state.sel, 'node:spark3');
    state.applyLive(Estate.fromJson(liveEstateJson()..remove('k8s')));
    expect(state.sel, 'edge');
  });
}
