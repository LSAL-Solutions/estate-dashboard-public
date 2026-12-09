import 'dart:ui' show Canvas, PictureRecorder;

import 'package:estate_dashboard/console/live/cluster_scene.dart';
import 'package:estate_dashboard/console/live/flow.dart';
import 'package:estate_dashboard/console/live/rates.dart';
import 'package:estate_dashboard/console/live/scene.dart';
import 'package:estate_dashboard/console/model/estate_data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Offset, TextAlign;

import 'helpers.dart';

void main() {
  group('the map draws only measured traffic', () {
    test('a request line carries its callee\'s measured inflow, shared among the lines into it; an unmeasured callee or a lookup has none', () {
      final Estate e = Estate.fromJson(liveEstateJson());
      final FlowRates rates = FlowRates(e, const [
        ('tunnel:quantlay', 'cf', FlowKind.request),
        ('edge', 'cf', FlowKind.request),
        ('cf', 'web', FlowKind.request),
        ('etcd', 'web', FlowKind.request),
        ('dns', 'web', FlowKind.lookup),
        ('cf', 'tunnel:quantlay', FlowKind.request),
      ]);
      // cloudflared and the web cell each measure 12.5 a second and each have two lines in
      expect(rates.of('tunnel:quantlay', 'cf', FlowKind.request), 6.25);
      expect(rates.of('cf', 'web', FlowKind.request), 6.25);
      // the tunnel measures nothing; lookups are not measured
      expect(rates.of('cf', 'tunnel:quantlay', FlowKind.request), isNull);
      expect(rates.of('dns', 'web', FlowKind.lookup), isNull);
    });

    test('a line the service measured carries its own rate; the rest of the callee\'s inflow is shared among the others', () {
      final Map<String, dynamic> j = liveEstateJson();
      j['edges'] = <Object?>[
        ...(j['edges'] as List),
        {'from': 'cf', 'to': 'web', 'kind': 'traffic', 'rate': 10.0, 'source': 'mesh'},
        {'from': 'etcd', 'to': 'web', 'kind': 'traffic', 'rate': 0, 'source': 'mesh'},
      ];
      final Estate e = Estate.fromJson(j);
      expect(e.edges.where((x) => x.measured).length, 2);
      final FlowRates rates = FlowRates(e, const [
        ('cf', 'web', FlowKind.request),
        ('etcd', 'web', FlowKind.request),
        ('edge', 'web', FlowKind.request),
      ]);
      // measured: its own rate, zero included (an idle line is a measurement)
      expect(rates.of('cf', 'web', FlowKind.request), 10.0);
      expect(rates.of('etcd', 'web', FlowKind.request), 0.0);
      // the web cell measures 12.5 a second: 2.5 is left for the one unmeasured line
      expect(rates.of('edge', 'web', FlowKind.request), 2.5);
      // a declared edge (no rate, no source) is not measured
      expect(MapEdge.fromJson({'from': 'a', 'to': 'b', 'kind': 'traffic'})!.measured, isFalse);
      expect(MapEdge.fromJson({'from': 'a', 'to': 'b', 'rate': -1, 'source': 'mesh'})!.measured, isFalse);
    });

    test('a storage line settles in for two minutes after its writer last wrote, and lies still after', () {
      final Map<String, dynamic> j = liveEstateWithLakeJson(lake: lakeRichJson());
      final double at = DateTime.parse(j['at'] as String).millisecondsSinceEpoch / 1000;
      final Map<String, dynamic> odds = ((j['lake'] as Map)['pollers'] as List).first as Map<String, dynamic>;
      const List<(String, String, FlowKind)> line = [('k8s:datalake/odds', 'k8s:datalake/garage', FlowKind.storage)];

      odds['lastSuccessAt'] = at - 30;
      expect(FlowRates(Estate.fromJson(j), line).of('k8s:datalake/odds', 'k8s:datalake/garage', FlowKind.storage), greaterThan(0));
      odds['lastSuccessAt'] = at - 600;
      expect(FlowRates(Estate.fromJson(j), line).of('k8s:datalake/odds', 'k8s:datalake/garage', FlowKind.storage), 0);
      // a writer the estate says nothing about: no rate at all
      expect(FlowRates(Estate.fromJson(j), const [('k8s:datalake/nflverse-mirror', 'k8s:datalake/garage', FlowKind.storage)]).of('k8s:datalake/nflverse-mirror', 'k8s:datalake/garage', FlowKind.storage), isNull);
    });

    test('dots a second: one per request below one a second, a log scale above, never more than twelve', () {
      expect(FlowArt.emission(0.1), 0.1);
      expect(FlowArt.emission(1), 1);
      expect(FlowArt.emission(8), 4);
      expect(FlowArt.emission(1e6), 12);
    });
  });

  group('the live map counts its dots, and a new reading never makes them jump', () {
    test('a dot is one of its kind while the busiest line carries two a second or fewer, else a round number of them', () {
      expect(FlowArt.unitFor(0.13), 1);
      expect(FlowArt.unitFor(2), 1);
      expect(FlowArt.unitFor(2.1), 2);
      expect(FlowArt.unitFor(9), 5);
      expect(FlowArt.unitFor(22.8), 20);
      expect(FlowArt.unitFor(45.6), 50);
      expect(FlowArt.unitFor(1e5), 50000);
      final SceneFlow quiet = SceneFlow(from: 'a', to: 'b', kind: FlowKind.request, points: const [Offset.zero, Offset(10, 0)], rate: 0.4);
      final SceneFlow busy = SceneFlow(from: 'c', to: 'd', kind: FlowKind.message, points: const [Offset.zero, Offset(10, 0)], rate: 22.8);
      final SceneFlow still = SceneFlow(from: 'e', to: 'f', kind: FlowKind.lookup, points: const [Offset.zero, Offset(10, 0)]);
      expect(FlowArt.unitsOf([quiet, busy, still]), {FlowKind.request: 1, FlowKind.message: 20});
    });

    final Canvas canvas = Canvas(PictureRecorder());
    final SceneFlow line = SceneFlow(from: 'sealer', to: 'data', kind: FlowKind.message, points: const [Offset.zero, Offset(500, 0)], phase: 0.3, rate: 1);
    final double travel = 500 / FlowArt.speedOf(FlowKind.message);

    test('a line first drawn is already running: its dots one gap apart all along it', () {
      final FlowEmitters dots = FlowEmitters();
      dots.paint(canvas, line, 10, 1);
      final List<double> at = dots.positions(line, 10);
      expect(at, hasLength(5)); // five seconds across, one a second
      for (int i = 1; i < at.length; i++) {
        expect(at[i - 1] - at[i], closeTo(1 / travel, 1e-9));
      }
      expect(at.last, closeTo(0.3 / travel, 1e-9));
    });

    test('when the rate changes, every dot already out keeps its place and its pace; only the next ones leave more often', () {
      final FlowEmitters dots = FlowEmitters();
      double t = 10;
      dots.paint(canvas, line, t, 1);
      for (int i = 0; i < 90; i++) {
        t += 1 / 60;
        dots.paint(canvas, line, t, 1);
      }
      final List<double> before = dots.positions(line, t);
      // a new reading: three times the traffic
      const double frame = 1 / 60;
      t += frame;
      dots.paint(canvas, line, t, 3);
      final List<double> after = dots.positions(line, t);
      final List<double> moved = [for (final p in before) if (p + frame / travel <= 1) p + frame / travel];
      expect(after.length, greaterThanOrEqualTo(moved.length));
      for (int i = 0; i < moved.length; i++) {
        expect(after[i], closeTo(moved[i], 1e-9), reason: 'dot $i kept its place');
      }
      // over the next ten seconds the line fills at the new rate, at the same pace
      for (int i = 0; i < 600; i++) {
        t += frame;
        dots.paint(canvas, line, t, 3);
      }
      final List<double> settled = dots.positions(line, t);
      expect(settled.length, inInclusiveRange(14, 16));
      for (int i = 1; i < settled.length; i++) {
        expect(settled[i - 1] - settled[i], closeTo(1 / 3 / travel, 1e-6));
      }
    });

    test('when the traffic stops, no more leave and those out finish their way', () {
      final FlowEmitters dots = FlowEmitters();
      double t = 10;
      dots.paint(canvas, line, t, 1);
      final int out = dots.positions(line, t).length;
      t += 0.5;
      dots.paint(canvas, line, t, 0);
      expect(dots.positions(line, t), hasLength(lessThanOrEqualTo(out)));
      expect(dots.positions(line, t), isNotEmpty);
      for (int i = 0; i < 6 * 60; i++) {
        t += 1 / 60;
        dots.paint(canvas, line, t, 0);
      }
      expect(dots.positions(line, t), isEmpty);
    });

    test('after a pause (the tab hidden, the kind filtered off) a line starts afresh, already full', () {
      final FlowEmitters dots = FlowEmitters();
      dots.paint(canvas, line, 10, 1);
      dots.paint(canvas, line, 60, 1);
      final List<double> at = dots.positions(line, 60);
      expect(at, hasLength(5));
      expect(at.last, closeTo(0.3 / travel, 1e-9));
    });

    test('messages ride the whole way across the bus: a path from each publisher to each subscriber through the tube, carrying what the bus measured; the lines they ride drawn still', () {
      final Scene scene = ClusterScene.build(Estate.fromJson(clusterEstateJson()), width: 1500);
      final SceneTube tube = scene.tube!;
      const Set<String> publishers = {'k8s:quantlay/quantlay-sealer', 'k8s:quantlay-lab/quantlay-sealer', 'k8s:ml/quantlay-live-lab', 'k8s:ml/quantlay-live-prod'};
      const Set<String> subscribers = {'k8s:quantlay/quantlay-data', 'k8s:quantlay-lab/quantlay-data'};
      expect({for (final t in scene.transits) (t.from, t.to)}, {for (final a in publishers) for (final b in subscribers) (a, b)});
      for (final t in scene.transits) {
        expect(t.kind, FlowKind.message);
        expect(t.points.where((p) => (p.dx - tube.rect.center.dx).abs() < 1e-6), hasLength(2), reason: '${t.from} → ${t.to} runs along the tube');
        expect((t.points.first - scene.glyph(t.from)!.center).distance, lessThan(scene.glyph(t.from)!.radius + 6));
        expect((t.points.last - scene.glyph(t.to)!.center).distance, lessThan(scene.glyph(t.to)!.radius + 6));
      }
      expect(scene.transits.fold<double>(0, (s, t) => s + t.rate!), closeTo(45.6, 1e-9));
      for (final f in scene.flows) {
        expect(f.relayed, f.kind == FlowKind.message && (f.from == 'nats' || f.to == 'nats'), reason: '${f.from} → ${f.to}');
      }
      // what a dot stands for is on the map
      expect(scene.texts.where((t) => t.text == 'ONE DOT = 1 REQUEST · 1 ANSWER · 20 MESSAGES' && t.align == TextAlign.right), hasLength(1));
      // a new reading of the bus keeps the same paths, so their dots carry on
      final Map<String, dynamic> j = clusterEstateJson();
      ((j['nodes'] as List).last as Map<String, dynamic>)['reading'] = {'thr': 40.0, 'p99': null, 'err': null, 'sat': null, 'headline': {'label': 'msg/s', 'value': '40.00'}};
      final Scene next = ClusterScene.build(Estate.fromJson(j), width: 1500);
      expect({for (final t in next.transits) (t.from, t.to)}, {for (final t in scene.transits) (t.from, t.to)});
      expect(next.transits.fold<double>(0, (s, t) => s + t.rate!), closeTo(40, 1e-9));
    });
  });
}
