import 'dart:math' as math;

import 'package:estate_dashboard/console/console_state.dart';
import 'package:estate_dashboard/console/live/cluster_scene.dart';
import 'package:estate_dashboard/console/live/live_map.dart';
import 'package:estate_dashboard/console/live/scene.dart';
import 'package:estate_dashboard/console/model/estate_data.dart';
import 'package:estate_dashboard/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

/// The live estate with the lake, the ML workspace and three more namespaces with no tunnel of
/// their own (home, sandbox, monitoring): more backs than the classic board ever held; and
/// [more] namespaces of four services each past those.
Map<String, dynamic> crowdedEstateJson({int more = 0}) {
  final Map<String, dynamic> j = liveEstateWithLakeJson();
  final List<Object?> ml = [for (final n in liveEstateWithMlJson()['nodes'] as List) if ((n as Map)['group'] == 'ns:ml') n];
  Map<String, dynamic> node(String ns, String name) => {
        'id': 'k8s:$ns/$name', 'name': name, 'type': 'CONTAINERS', 'group': 'ns:$ns', 'vendor': 'k3s', 'x': 0, 'y': 0, 'env': 'shared', 'owner': ns, 'path': 'K3S › NS · ${ns.toUpperCase()}', 'cost': 0.0,
        'kind': 'Deployment', 'tier': 'app', 'status': 'OK', 'detail': 'restarts 0 · spark1', 'slo': null,
        'reading': {'thr': null, 'p99': null, 'err': null, 'sat': null, 'breakerOpen': false, 'headline': null},
        'fleet': {'size': 1, 'what': 'deployment pods', 'bad': 0},
        'workload': {'kind': 'deployment', 'namespace': ns, 'name': name},
        'runbook': [{'step': 'Show pods and recent events', 'kind': 'READ'}],
        'pods': [{'name': '$name-0', 'node': 'spark1', 'ready': true, 'restarts': 0}],
      };
  j['nodes'] = <Object?>[
    ...(j['nodes'] as List),
    ...ml,
    for (final n in ['axis-study', 'lan-dns-spark1', 'lan-dns-spark3']) node('home', n),
    for (final n in ['whoami', 'echo']) node('sandbox', n),
    for (final n in ['grafana', 'loki', 'tempo', 'alloy', 'mimir']) node('monitoring', n),
    for (int i = 0; i < more; i++)
      for (final n in ['api', 'worker', 'cache', 'db']) node('team-$i', n),
  ];
  return j;
}

void main() {
  setUpAll(noRuntimeFonts);

  test('however many namespaces there are, every field is whole and its glyphs stay in it, above the platform band', () {
    final Estate estate = Estate.fromJson(crowdedEstateJson());
    for (final double w in ClusterScene.widths) {
      final Scene scene = ClusterScene.build(estate, width: w);
      for (final f in scene.fields) {
        if (scene.bandRect != null && w < 1150) expect(f.rect.bottom, lessThanOrEqualTo(scene.bandRect!.top), reason: '${f.id} above the band at $w');
        expect(f.rect.bottom, lessThanOrEqualTo(scene.size.height), reason: '${f.id} on the board at $w');
      }
      for (final g in scene.glyphs) {
        final String? ns = g.node?.namespace;
        final SceneField? field = scene.fields.where((f) => f.ns != null && f.ns == ns).firstOrNull;
        if (field == null || g.id.startsWith('well:')) continue;
        expect(field.rect.contains(g.center), isTrue, reason: '${g.id} inside ${field.id} at $w');
        if (scene.bandRect != null && w < 1150) expect(scene.bandRect!.contains(g.center), isFalse, reason: '${g.id} clear of the band at $w');
      }
    }
    // packed, they fit the classic 660; many more, and the board grows to hold them instead of
    // clamping one into the band
    expect(ClusterScene.build(estate, width: 1000).size.height, 660);
    final Estate more = Estate.fromJson(crowdedEstateJson(more: 8));
    final Scene grown = ClusterScene.build(more, width: 1000);
    expect(grown.size.height, greaterThan(660));
    for (final f in grown.fields) {
      expect(f.rect.bottom, lessThanOrEqualTo(grown.bandRect!.top), reason: '${f.id} above the band');
    }
    // a modest estate keeps the classic 660
    expect(ClusterScene.build(Estate.fromJson(liveEstateJson()), width: 1000).size.height, 660);
  });

  // The owner's cluster (2026-10-05): namespaces that need little room share a row, a row is
  // full, a namespace no line crosses fills the room under the lanes, every grid is centred in its
  // field, and no line runs through a field it does not end in. On the classic board and wide.
  for (final double w in ClusterScene.widths) {
    test('at $w the namespaces are packed: full rows, centred grids, no line through a field it does not end in', () {
      final Scene scene = ClusterScene.build(Estate.fromJson(clusterEstateJson()), width: w);
      final SceneTube tube = scene.tube!;
      final List<SceneField> left = [for (final f in scene.fields) if (f.rect.right < tube.rect.left) f];
      final List<SceneField> right = [for (final f in scene.fields) if (f.rect.left > tube.rect.right) f];
      expect(left.length + right.length, scene.fields.length);
      // nothing overlaps
      for (final a in scene.fields) {
        for (final b in scene.fields) {
          if (a != b) expect(a.rect.deflate(0.5).overlaps(b.rect.deflate(0.5)), isFalse, reason: '${a.id} and ${b.id} at $w');
        }
      }
      // every row runs the column's width
      for (final column in [left, right]) {
        final double l = column.map((f) => f.rect.left).reduce(math.min), r = column.map((f) => f.rect.right).reduce(math.max);
        final Map<double, List<SceneField>> rows = {};
        for (final f in column) {
          rows.putIfAbsent(f.rect.top, () => []).add(f);
        }
        for (final row in rows.values) {
          expect(row.map((f) => f.rect.left).reduce(math.min), closeTo(l, 0.5), reason: '${row.map((f) => f.id)} starts the column at $w');
          expect(row.map((f) => f.rect.right).reduce(math.max), closeTo(r, 0.5), reason: '${row.map((f) => f.id)} ends it at $w');
          expect({for (final f in row) f.rect.height}, hasLength(1), reason: 'one height across a row at $w');
        }
      }
      // a namespace no tunnel feeds stands under the lanes, where the room was
      expect(left.where((f) => !f.fenced), isNotEmpty, reason: 'at $w');
      if (w > 1000) {
        expect({for (final f in right) f.rect.top}.length, lessThan(right.length), reason: 'two namespaces share a row at $w');
      }
      // each field's grid is centred in it (beside the lake's strata in the lake)
      for (final f in scene.fields) {
        final List<SceneGlyph> gs = [for (final g in scene.glyphs) if (g.node?.namespace == f.ns && !g.id.startsWith('well:')) g];
        if (gs.isEmpty) continue;
        final double xs = (gs.map((g) => g.center.dx).reduce(math.min) + gs.map((g) => g.center.dx).reduce(math.max)) / 2;
        final double ys = (gs.map((g) => g.center.dy).reduce(math.min) + gs.map((g) => g.center.dy).reduce(math.max)) / 2;
        final double room = f.ns == 'datalake' ? 176 : 0;
        expect(xs, closeTo((f.rect.left + f.rect.right - room) / 2, 1), reason: '${f.id} centred across at $w');
        expect(ys + 2, closeTo(f.rect.top + 30 + (f.rect.height - 34) / 2, 1), reason: '${f.id} centred down at $w');
      }
      // a line runs through no field but its ends'
      for (final fl in scene.flows) {
        final Set<String?> ends = {scene.glyph(fl.from)?.node?.namespace, scene.glyph(fl.to)?.node?.namespace};
        for (final f in scene.fields) {
          if (ends.contains(f.ns)) continue;
          for (int i = 1; i < fl.points.length; i++) {
            final Offset a = fl.points[i - 1], b = fl.points[i];
            final int steps = math.max(1, ((b - a).distance / 2).ceil());
            for (int k = 0; k <= steps; k++) {
              final Offset q = Offset.lerp(a, b, k / steps)!;
              expect(f.rect.deflate(2).contains(q), isFalse, reason: '${fl.from} → ${fl.to} crosses ${f.id} at $w');
            }
          }
        }
      }
    });
  }

  testWidgets('a new reading of the estate (every ten seconds) keeps the map it is drawn on, so the dots carry on instead of starting over', (tester) async {
    EstateData.current = Estate.fromJson(clusterEstateJson());
    await pumpConsole(tester, const EstateApp());
    await tester.tap(find.text('Got it · open the console'));
    await settle(tester);
    final ConsoleState state = tester.widget<ConsoleScope2>(find.byType(ConsoleScope2)).notifier!;
    for (final bool pane in [true, false]) {
      if (state.paneOpen != pane) state.togglePane();
      await settle(tester, frames: 8);
      final State map = tester.state(find.byType(LiveMap));
      for (final double thr in [40.0, 52.3, 12.0]) {
        final Map<String, dynamic> j = clusterEstateJson();
        ((j['nodes'] as List).last as Map<String, dynamic>)['reading'] = {'thr': thr, 'p99': null, 'err': null, 'sat': null, 'headline': {'label': 'msg/s', 'value': '$thr'}};
        state.applyLive(Estate.fromJson(j));
        await settle(tester, frames: 3);
        expect(tester.widget<LiveMap>(find.byType(LiveMap)).scene.tube!.rate, thr);
        expect(identical(tester.state(find.byType(LiveMap)), map), isTrue, reason: 'the same map at $thr msg/s, pane ${pane ? 'open' : 'closed'}');
      }
    }
    await unmount(tester);
  });

  testWidgets('closing the pane widens the map even with many namespaces, in a tall window as in a short one; opening it narrows it again', (tester) async {
    EstateData.current = Estate.fromJson(crowdedEstateJson());
    await pumpConsole(tester, const EstateApp());
    await tester.tap(find.text('Got it · open the console'));
    await settle(tester);
    final ConsoleState state = tester.widget<ConsoleScope2>(find.byType(ConsoleScope2)).notifier!;
    double boardWidth() => tester.widget<LiveMap>(find.byType(LiveMap)).scene.size.width;
    for (final Size window in const [Size(1540, 1000), Size(1600, 700)]) {
      tester.view.physicalSize = window;
      await settle(tester, frames: 6);
      final double open = boardWidth();
      if (state.paneOpen) state.togglePane();
      await settle(tester, frames: 10);
      expect(boardWidth(), greaterThan(open), reason: 'pane closed widens the board in $window');
      state.togglePane();
      await settle(tester, frames: 10);
      expect(boardWidth(), open, reason: 'pane open narrows it again in $window');
    }
    tester.view.physicalSize = const Size(1440, 900);
    await settle(tester, frames: 6);
    await unmount(tester);
  });
}
