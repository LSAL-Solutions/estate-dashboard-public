import 'dart:math' as math;

import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/estate_theme.dart';
import '../console_state.dart';
import '../model/estate_data.dart';
import 'cluster_scene.dart';
import 'geometry.dart';
import 'glyph.dart';
import 'live_map.dart';
import 'palette.dart';
import 'rates.dart';
import 'scene.dart';

/// One service drilled to its pod: the pod drawn as a station — its containers as chambers
/// inside, memory as the ring, readings in fixed corners, restarts — with what calls it on the
/// left (streamlines into its port), what it calls on the right (each line by kind of traffic),
/// and the node it runs on as the ground beneath.
class PodLive extends StatelessWidget {
  const PodLive({super.key, required this.node, this.hub});
  final ServiceNode node;
  final MapCameraHub? hub;

  static const Size board = Size(1000, 600);
  static const Offset centre = Offset(500, 268);
  static const double radius = 150;

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final WorkloadDetail? detail = state.sel == node.id ? state.detail : null;
    final Scene scene = _scene(EstateData.current, node);
    final List<ContainerRow> containers = detail?.pods.firstOrNull?.containers ?? const [];
    final bool proxy = containers.any((c) => c.name == 'linkerd-proxy');
    final List<(String, String, bool?, int, bool)> chambers = [
      if (containers.isEmpty) (node.name, detail == null ? (state.detailError == null ? 'reading the workload…' : 'not read: ${state.detailError}') : 'no container read', null, 0, false),
      for (final c in containers.take(4)) (c.name, _image(c.image), c.ready, c.restarts, false),
      if (!proxy) ('linkerd-proxy', 'planned · per-edge rates', null, 0, true),
    ];
    const double cw = 220, ch = 58, gap = 10;
    final double total = chambers.length * ch + (chambers.length - 1) * gap;
    return LiveMap(
      scene: scene,
      hub: hub,
      padding: const EdgeInsets.only(right: 84),
      boardChildren: [
        for (final (i, c) in chambers.indexed)
          Positioned(
            left: centre.dx - cw / 2,
            top: centre.dy - total / 2 + i * (ch + gap),
            width: cw,
            height: ch,
            child: _Chamber(name: c.$1, sub: c.$2, ready: c.$3, restarts: c.$4, planned: c.$5),
          ),
      ],
    );
  }

  static String _image(String? image) {
    if (image == null) return '';
    final String last = image.split('/').last;
    final int at = last.indexOf('@sha256:');
    return at < 0 ? last : '${last.substring(0, at)}@${last.substring(at + 8, math.min(last.length, at + 15))}';
  }

  static final Map<Object, Scene> _cache = {};

  static Scene _scene(Estate estate, ServiceNode node) {
    final Object key = (identityHashCode(estate), node.id);
    final Scene? hit = _cache[key];
    if (hit != null) return hit;
    if (_cache.length > 8) _cache.clear();
    return _cache[key] = _build(estate, node);
  }

  static Scene _build(Estate estate, ServiceNode node) {
    final Map<String, ServiceNode> byId = {for (final n in estate.nodes) n.id: n};
    final List<(String, String, FlowKind)> lines = [
      for (final e in estate.edges)
        if (e.from == node.id || e.to == node.id) (e.from, e.to, switch (e.kind) { 'settle' => FlowKind.storage, 'lookup' => FlowKind.lookup, 'async' => FlowKind.message, _ => FlowKind.request }),
      for (final k in ClusterScene.knownFlows)
        if ((k.$1 == node.id || k.$2 == node.id) && byId.containsKey(k.$1) && byId.containsKey(k.$2)) k,
    ];
    final List<String> callers = {for (final l in lines) if (l.$2 == node.id && l.$1 != node.id) l.$1}.toList();
    final List<String> callees = {for (final l in lines) if (l.$1 == node.id && l.$2 != node.id) l.$2}.toList();
    // a neighbour that both calls the pod and is called by it is drawn once, among the calls,
    // with a line each way
    final Set<String> both = {for (final c in callers) if (callees.contains(c)) c};
    callers.removeWhere(both.contains);
    final List<SceneGlyph> glyphs = [];
    final List<SceneFlow> flows = [];
    // what each line carries, from the estate's readings (none measured: drawn still)
    final FlowRates rates = FlowRates(estate, lines);
    final GlyphStatus status = glyphStatusOf(node);
    glyphs.add(SceneGlyph(
      id: node.id,
      kind: glyphKindOf(node),
      center: centre,
      radius: radius,
      sat: node.reading.satKnown ? node.reading.sat : null,
      pods: [for (final p in node.pods ?? const <MapPod>[]) estate.k8sNodeList.indexWhere((k) => k.name == p.node).clamp(0, 9)],
      status: status,
      node: node,
      selectable: false,
      iconless: true,
    ));
    void side(List<String> ids, double x, bool inbound) {
      final double pitch = math.min(140, 460 / math.max(1, ids.length));
      final double top = centre.dy - pitch * (ids.length - 1) / 2;
      for (final (i, id) in ids.indexed) {
        final ServiceNode n = byId[id]!;
        final Offset c = Offset(x, top + pitch * i);
        glyphs.add(SceneGlyph(id: id, kind: glyphKindOf(n), center: c, radius: 22, label: n.name.length > 18 ? '${n.name.substring(0, 17)}…' : n.name, sub: n.namespace ?? n.group, ghost: true, node: n));
        final FlowKind kind = lines.firstWhere((l) => inbound ? (l.$1 == id && l.$2 == node.id) : (l.$1 == node.id && l.$2 == id)).$3;
        final FlowKind k = kind == FlowKind.request && glyphKindOf(n) == GlyphKind.engine ? FlowKind.inference : kind;
        if (inbound) {
          // streamlines: a caller's requests fan out and converge on the port, the rate shared
          final double? share = rates.of(id, node.id, k) == null ? null : rates.of(id, node.id, k)! / 3;
          for (final dy in const [-18.0, 0.0, 18.0]) {
            final Offset port = Offset(centre.dx - 110, centre.dy + dy * 0.3);
            flows.add(SceneFlow(from: id, to: node.id, kind: k, points: hCurve(c + const Offset(28, 0), Offset(c.dx + (port.dx - c.dx) * 0.55, c.dy + dy)) + hCurve(Offset(c.dx + (port.dx - c.dx) * 0.55, c.dy + dy), port).skip(1).toList(), phase: (dy + 18) / 54, rate: share));
          }
        } else {
          final double a = math.atan2(c.dy - centre.dy, c.dx - centre.dx);
          final Offset from = centre + Offset(math.cos(a), math.sin(a)) * (radius + 18);
          flows.add(SceneFlow(from: node.id, to: id, kind: k, points: hCurve(from, c - const Offset(28, 0)), phase: i / math.max(1, ids.length), rate: rates.of(node.id, id, k)));
          if (both.contains(id)) {
            // and what it sends back, a little below
            final FlowKind back = lines.firstWhere((l) => l.$1 == id && l.$2 == node.id).$3;
            flows.add(SceneFlow(from: id, to: node.id, kind: back, points: hCurve(c - const Offset(28, -12), from + const Offset(0, 12)), phase: (i + 0.5) / math.max(1, ids.length), rate: rates.of(id, node.id, back)));
          }
        }
      }
    }

    side(callers, 110, true);
    side(callees, 890, false);

    // readings in fixed corners; the node as the ground beneath
    final Reading r = node.reading;
    final int restarts = (node.pods ?? const <MapPod>[]).fold(0, (a, p) => a + p.restarts);
    String rps() => r.thrKnown ? '${r.thr < 10 ? r.thr.toStringAsFixed(2) : r.thr.toStringAsFixed(0)} rps' : '— rps';
    String p99() => r.p99Known && r.p99 > 0 ? (r.p99 >= 1000 ? '${(r.p99 / 1000).toStringAsFixed(1)} s p99' : '${r.p99} ms p99') : '— p99';
    String err() => r.errKnown ? '${r.err.toStringAsFixed(1)}% errors' : '— errors';
    final List<SceneText> texts = [
      SceneText(centre + const Offset(-radius - 14, -radius + 30), rps(), style: SceneTextStyle.flowLabel, align: TextAlign.right),
      SceneText(centre + const Offset(radius + 14, -radius + 30), p99(), style: SceneTextStyle.flowLabel),
      SceneText(centre + const Offset(-radius - 14, radius - 6), err(), style: SceneTextStyle.flowLabel, align: TextAlign.right),
      SceneText(centre + const Offset(radius + 14, radius - 6), '$restarts restart${restarts == 1 ? '' : 's'}', style: SceneTextStyle.flowLabel),
      if (r.satKnown) SceneText(centre + const Offset(0, -radius - 26), 'MEMORY ${(r.sat * 100).round()}% OF LIMIT', style: SceneTextStyle.caption, align: TextAlign.center),
      SceneText(const Offset(110, 34), callers.isEmpty ? '' : 'CALLED BY', style: SceneTextStyle.caption, align: TextAlign.center),
      SceneText(const Offset(890, 34), callees.isEmpty ? '' : 'CALLS', style: SceneTextStyle.caption, align: TextAlign.center),
    ];
    final List<SceneField> fields = [];
    final String? host = node.pods?.map((p) => p.node).whereType<String>().firstOrNull;
    final K8sNode? k = host == null ? null : estate.k8sNodes[host];
    if (k != null) {
      fields.add(SceneField(
        id: 'node:${k.name}',
        label: '${k.name.toUpperCase()}${k.ip == null ? '' : ' · ${k.ip}'}${k.arm == null ? '' : ' · GPU ARM ${k.arm!.toUpperCase()}'}${k.pods == null ? '' : ' · ${k.pods} PODS'}',
        rect: Rect.fromLTWH(170, centre.dy + radius + 52, 660, 40),
        fill: Color.lerp(LivePalette.node(k.color), LivePalette.white, 0.86)!,
        fenced: false,
      ));
      flows.add(SceneFlow(from: node.id, to: 'node:${k.name}', kind: FlowKind.lookup, points: [centre + const Offset(0, radius + 18), centre + const Offset(0, radius + 50)]));
    }
    return Scene(size: board, glyphs: glyphs, flows: flows, texts: texts, fields: fields);
  }
}

class _Chamber extends StatelessWidget {
  const _Chamber({required this.name, required this.sub, required this.ready, required this.restarts, required this.planned});
  final String name;
  final String sub;
  final bool? ready;
  final int restarts;
  final bool planned;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: planned ? LivePalette.paper : LivePalette.white,
        borderRadius: BorderRadius.circular(EstateShape.card),
        border: Border.all(color: planned ? LivePalette.outline : LivePalette.ink, width: planned ? 1 : 1.6),
      ),
      child: Row(
        spacing: 10,
        children: [
          Icon(planned ? Icons.shield_outlined : ready == false ? Icons.error_outline : Icons.check_circle_outline, size: 20, color: planned ? LivePalette.muted : ready == false ? LivePalette.ember : LivePalette.ink),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: GoogleFonts.archivo(fontSize: 14, fontWeight: FontWeight.w600, color: planned ? LivePalette.muted : LivePalette.ink)),
                Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: GoogleFonts.ibmPlexMono(fontSize: 10, color: LivePalette.muted)),
              ],
            ),
          ),
          if (restarts > 0) Text('↻$restarts', style: GoogleFonts.ibmPlexMono(fontSize: 11, color: LivePalette.brassDeep)),
        ],
      ),
    );
  }
}
