import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../model/estate_data.dart';
import 'cluster_scene.dart';
import 'geometry.dart';
import 'glyph.dart';
import 'palette.dart';
import 'rates.dart';
import 'scene.dart';

/// One namespace, drilled into: its workloads as large glyphs in columns by how far traffic
/// travels to reach them, the neighbours they talk to drawn as ghosts outside the fence
/// (callers on the left, what they call on the right), and the fence all round with a gate
/// wherever a line crosses it.
class NamespaceScene {
  const NamespaceScene._();

  static const Size board = Size(1000, 660);
  static const Rect _field = Rect.fromLTRB(170, 30, 830, 560);

  static Scene build(Estate estate, String ns) {
    final List<ServiceNode> members = estate.nodes.where((n) => n.namespace == ns).toList();
    final Map<String, ServiceNode> byId = {for (final n in estate.nodes) n.id: n};
    final Set<String> inside = {for (final n in members) n.id};

    // every line touching the namespace: the service's edges and the paths the console knows
    final List<(String, String, FlowKind)> lines = [
      for (final e in estate.edges)
        if (inside.contains(e.from) || inside.contains(e.to)) (e.from, e.to, switch (e.kind) { 'settle' => FlowKind.storage, 'lookup' => FlowKind.lookup, 'async' => FlowKind.message, _ => FlowKind.request }),
      for (final k in ClusterScene.knownFlows)
        if ((inside.contains(k.$1) || inside.contains(k.$2)) && byId.containsKey(k.$1) && byId.containsKey(k.$2)) k,
    ];

    // what each line carries, from the estate's readings (none measured: drawn still)
    final FlowRates rates = FlowRates(estate, lines);

    // depth: how many hops from where traffic enters the namespace
    final Map<String, int> depth = {};
    final List<String> queue = [];
    for (final (from, to, _) in lines) {
      if (inside.contains(to) && !inside.contains(from) && !depth.containsKey(to)) {
        depth[to] = 0;
        queue.add(to);
      }
    }
    while (queue.isNotEmpty) {
      final String id = queue.removeAt(0);
      for (final (from, to, _) in lines) {
        if (from == id && inside.contains(to) && !depth.containsKey(to)) {
          depth[to] = depth[id]! + 1;
          queue.add(to);
        }
      }
    }
    final int deepest = depth.values.fold(0, math.max);
    final List<ServiceNode> ordered = ClusterScene.ordered(members, estate.edges);
    for (final n in ordered) {
      depth.putIfAbsent(n.id, () => glyphStatusOf(n) == GlyphStatus.idle ? deepest + 1 : math.min(deepest + 1, math.max(1, deepest)));
    }
    final int cols = math.max(1, depth.values.fold(0, math.max) + 1);
    final Map<int, List<ServiceNode>> byCol = {};
    for (final n in ordered) {
      byCol.putIfAbsent(depth[n.id]!, () => []).add(n);
    }

    final List<SceneGlyph> glyphs = [];
    final double inner = _field.width - 80;
    final double r = members.length > 12 ? 18 : 24;
    for (final entry in byCol.entries) {
      final int col = entry.key;
      final List<ServiceNode> list = entry.value;
      final double x = _field.left + 40 + inner * (col + 0.5) / cols;
      final double rowPitch = math.min(132, (_field.height - 80) / math.max(1, list.length));
      final double top = _field.center.dy - rowPitch * (list.length - 1) / 2;
      for (final (i, n) in list.indexed) {
        final SceneGlyph base = ClusterScene.glyphFor(n, Offset(x, top + rowPitch * i), r);
        glyphs.add(base);
      }
    }

    // neighbours as ghosts: callers on the left, callees on the right
    final List<String> callers = [], callees = [];
    for (final (from, to, _) in lines) {
      if (!inside.contains(from) && !callers.contains(from) && byId.containsKey(from)) callers.add(from);
      if (!inside.contains(to) && !callees.contains(to) && byId.containsKey(to)) callees.add(to);
    }
    void ghosts(List<String> ids, double x) {
      final double pitch = math.min(110, (_field.height - 60) / math.max(1, ids.length));
      final double top = _field.center.dy - pitch * (ids.length - 1) / 2;
      for (final (i, id) in ids.indexed) {
        final ServiceNode n = byId[id]!;
        glyphs.add(SceneGlyph(id: id, kind: glyphKindOf(n), center: Offset(x, top + pitch * i), radius: 16, label: n.name.length > 18 ? '${n.name.substring(0, 17)}…' : n.name, sub: n.namespace ?? n.group, ghost: true, node: n));
      }
    }
    // a neighbour that both sends and receives (the bus) sits under the field
    final List<String> both = [for (final c in callers) if (callees.contains(c)) c];
    ghosts([for (final c in callers) if (!both.contains(c)) c], 80);
    ghosts([for (final c in callees) if (!both.contains(c)) c], 920);
    for (final (i, id) in both.indexed) {
      final ServiceNode n = byId[id]!;
      final double x = _field.center.dx + (i - (both.length - 1) / 2) * 160;
      glyphs.add(SceneGlyph(id: id, kind: glyphKindOf(n), center: Offset(x, _field.bottom + 40), radius: 16, label: n.name, sub: n.namespace ?? n.group, ghost: true, node: n, labelAbove: false));
    }

    // lines
    final Map<String, SceneGlyph> at = {for (final g in glyphs) g.id: g};
    final List<SceneFlow> flows = [];
    final Set<String> drawn = {};
    final List<Offset> gates = [];
    for (final (from, to, kind) in lines) {
      final SceneGlyph? a = at[from], b = at[to];
      if (a == null || b == null || !drawn.add('$from>$to')) continue;
      final FlowKind k = kind == FlowKind.request && b.kind == GlyphKind.engine ? FlowKind.inference : kind;
      final Offset d = b.center - a.center;
      final List<Offset> pts = d.dx.abs() >= d.dy.abs() * 0.5
          ? hCurve(a.center + Offset((d.dx >= 0 ? 1 : -1) * (a.radius + 6), 0), b.center - Offset((d.dx >= 0 ? 1 : -1) * (b.radius + 6), 0))
          : vCurve(a.center + Offset(a.radius * 0.6, (d.dy >= 0 ? 1 : -1) * (a.radius + 6)), b.center + Offset(b.radius * 0.6, -(d.dy >= 0 ? 1 : -1) * (b.radius + 6)));
      flows.add(SceneFlow(from: from, to: to, kind: k, points: pts, phase: ('$from>$to'.hashCode % 89) / 89, rate: rates.of(from, to, k)));
      gates.addAll(_crossings(pts));
    }

    final String label = '${ns.toUpperCase()} · ${members.isEmpty ? 'EMPTY' : '${members.length} WORKLOADS'}';
    return Scene(
      size: board,
      fields: [SceneField(id: ns, label: label, rect: _field, fill: members.isNotEmpty && members.first.env == 'lab' ? LivePalette.fieldLab : members.isNotEmpty && members.first.env == 'prod' ? LivePalette.fieldProd : LivePalette.field, ns: ns, fenceAll: true, gatePoints: gates)],
      glyphs: glyphs,
      flows: flows,
      texts: [
        SceneText(Offset(80, _field.top + 6), 'CALLERS', style: SceneTextStyle.caption, align: TextAlign.center),
        SceneText(Offset(920, _field.top + 6), 'CALLS', style: SceneTextStyle.caption, align: TextAlign.center),
      ],
    );
  }

  /// Where a line crosses the field's border.
  static List<Offset> _crossings(List<Offset> pts) {
    final List<Offset> out = [];
    final Rect f = _field;
    for (int i = 0; i < pts.length - 1; i++) {
      final Offset p = pts[i], q = pts[i + 1];
      for (final double x in [f.left + 3, f.right - 3]) {
        if ((p.dx - x) * (q.dx - x) <= 0 && p.dx != q.dx) {
          final double y = p.dy + (q.dy - p.dy) * (x - p.dx) / (q.dx - p.dx);
          if (y > f.top + 16 && y < f.bottom - 16) out.add(Offset(x, y));
        }
      }
      for (final double y in [f.top + 3, f.bottom - 3]) {
        if ((p.dy - y) * (q.dy - y) <= 0 && p.dy != q.dy) {
          final double x = p.dx + (q.dx - p.dx) * (y - p.dy) / (q.dy - p.dy);
          if (x > f.left + 16 && x < f.right - 16) out.add(Offset(x, y));
        }
      }
    }
    return out;
  }
}
