import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../model/estate_data.dart';
import 'flow.dart';
import 'geometry.dart';
import 'glyph.dart';
import 'palette.dart';
import 'rates.dart';
import 'scene.dart';

/// The cluster whole, laid out from the live estate: the edge as a column of tunnels on the
/// left; the namespaces the tunnels feed as lanes; the message bus as a tube beside them; the
/// namespaces the lanes call (model arms, ML, the lake) to the right; the platform's own
/// namespaces as wells along the foot. Inside a field, the service traffic enters first sits on
/// the left and the ones that talk across the cluster sit on the side they talk toward, so lines
/// stay short; lines between fields run orthogonally down the channels either side of the bus.
/// A namespace the console does not know becomes another field, so nothing is left off.
class ClusterScene {
  const ClusterScene._();

  static const Size board = Size(1000, 660);

  /// The platform's own namespaces, drawn as one well each along the foot of the cluster.
  static const Set<String> platformNamespaces = {'kube-system', 'linkerd', 'flux-system', 'arc-runners', 'arc-systems', 'shared-services', 'infra'};

  /// The order backends take when present.
  static const List<String> backendOrder = ['llm', 'ml', 'datalake'];

  /// Paths the console knows before the ops service derives them from the namespaces' network
  /// policies: from, to, kind. One is drawn only when both ends are on the map.
  static const List<(String, String, FlowKind)> knownFlows = [
    ('k8s:quantlay-lab/quantlay-web', 'k8s:quantlay-lab/session', FlowKind.request),
    ('k8s:quantlay-lab/session', 'k8s:quantlay-lab/desk', FlowKind.request),
    ('k8s:quantlay-lab/quantlay-web', 'k8s:quantlay-lab/quantlay-data', FlowKind.request),
    ('web', 'k8s:quantlay/quantlay-data', FlowKind.request),
    ('k8s:quantlay/quantlay-sealer', 'nats', FlowKind.message),
    ('k8s:quantlay-lab/quantlay-sealer', 'nats', FlowKind.message),
    ('nats', 'k8s:quantlay/quantlay-data', FlowKind.message),
    ('nats', 'k8s:quantlay-lab/quantlay-data', FlowKind.message),
    ('k8s:ml/quantlay-live-lab', 'nats', FlowKind.message),
    ('k8s:ml/quantlay-live-prod', 'nats', FlowKind.message),
    ('k8s:datalake/odds-poller', 'k8s:datalake/garage', FlowKind.storage),
    ('k8s:ml/quantmodel-lab', 'k8s:datalake/garage', FlowKind.storage),
    ('k8s:ml/quantmodel-prod', 'k8s:datalake/garage', FlowKind.storage),
    ('k8s:quantlay-ops/estate-console', 'k8s:quantlay-ops/quantlay-ops', FlowKind.request),
    ('k8s:quantlay-ops/quantlay-ops', 'k8s:quantlay-ops/prometheus', FlowKind.request),
  ];

  static const double _laneX = 134, _tubeW = 28;
  static const double _top = 48;

  /// Between two fields, across a row and down a column.
  static const double _fieldGap = 10;

  /// The lake's strata beside its glyphs.
  static const double _strataRoom = 176;

  /// The widest a field spreads its grid: past this the grid stays together, centred.
  static const double _maxPitch = 104;

  /// The widths [build] lays the cluster out at; the view keeps the one that fits largest.
  static const List<double> widths = [1000, 1100, 1200, 1300, 1400, 1500, 1600];

  /// Lays the cluster out on a board [width] wide (1000 is the classic board, 660 tall). From
  /// 1150 across the board turns wide: the fields take more columns and so fewer rows, the
  /// platform's wells stand in a column on the right instead of a band along the foot, and the
  /// board is only as tall as its fields, so a wide, short view draws it larger.
  static Scene build(Estate estate, {double width = 1000}) {
    final bool wide = width >= 1150;
    final double right = width - 26;
    final double wellColW = wide ? 128 : 0, wellGap = wide ? 14 : 0;
    final double span = right - wellColW - wellGap - _laneX;
    final double laneW = (span - 64) * 0.5567, backW = span - 64 - laneW;
    final double tubeX = _laneX + laneW + 18, backX = tubeX + _tubeW + 18;
    final List<ServiceNode> nodes = estate.nodes;
    final Map<String, ServiceNode> byId = {for (final n in nodes) n.id: n};
    final List<SceneGlyph> glyphs = [];
    final List<SceneField> fields = [];
    final List<SceneText> texts = [];
    final List<SceneFlow> flows = [];
    final List<StratumBand> strata = [];
    final Map<String, String> wellOf = {}; // node id → the well glyph standing for it
    final Map<String, String> fieldOfGlyph = {};

    // every link on the map: the service's edges and the paths the console knows
    final List<(String, String, FlowKind)> links = [
      for (final e in estate.edges) (e.from, e.to, switch (e.kind) { 'settle' => FlowKind.storage, 'lookup' => FlowKind.lookup, 'async' => FlowKind.message, _ => FlowKind.request }),
      for (final k in knownFlows)
        if (byId.containsKey(k.$1) && byId.containsKey(k.$2)) k,
    ];
    // what each line carries, from the estate's readings (none measured: drawn still)
    final FlowRates rates = FlowRates(estate, links);

    // ---- partition ----
    final List<ServiceNode> edgeNodes = [for (final n in nodes) if (n.group == 'edge') n];
    final ServiceNode? bus = nodes.where((n) => n.id == 'nats' || (n.type.toUpperCase() == 'QUEUE' && n.name.toLowerCase() == 'nats')).firstOrNull;
    final Map<String, List<ServiceNode>> byField = {};
    for (final n in nodes) {
      if (n.group == 'edge' || n == bus) continue;
      byField.putIfAbsent(n.namespace ?? n.group, () => []).add(n);
    }
    String fieldOf(ServiceNode n) => n.namespace ?? n.group;

    // The namespaces a tunnel feeds, in the tunnels' order: the lanes.
    final List<String> tunnels = [for (final n in edgeNodes) if (n.id.startsWith('tunnel:')) n.id];
    final List<String> lanes = [];
    for (final from in [...tunnels, ...edgeNodes.map((n) => n.id)]) {
      for (final e in estate.edges) {
        if (e.from != from) continue;
        final ServiceNode? to = byId[e.to];
        if (to != null && byField.containsKey(fieldOf(to)) && !lanes.contains(fieldOf(to))) lanes.add(fieldOf(to));
      }
    }
    final List<String> wells = [for (final f in byField.keys) if (platformNamespaces.contains(f) && !lanes.contains(f)) f]..sort();
    final List<String> backs = [for (final f in byField.keys) if (!lanes.contains(f) && !wells.contains(f)) f]
      ..sort((a, b) {
        final int ia = backendOrder.indexOf(a), ib = backendOrder.indexOf(b);
        if (ia >= 0 || ib >= 0) return (ia < 0 ? 99 : ia).compareTo(ib < 0 ? 99 : ib);
        return a.compareTo(b);
      });
    final bool fixtures = estate.isFixture;
    if (fixtures && lanes.isEmpty) {
      // The board's fixtures have no tunnels: every other group becomes a lane.
      final List<String> all = [...backs];
      backs.clear();
      for (final (i, f) in all.indexed) {
        (i.isEven ? lanes : backs).add(f);
      }
    }

    // ---- the fields: each one's grid, then packed into rows down its column ----
    // a column is about 82 across: the classic board's 5 and 4, more as the board widens
    final int laneCols = math.max(5, ((laneW - 24) / 82).floor()), backCols = math.max(4, ((backW - 24) / 82).floor());
    // the facing column stacks the members that talk across; wide, two rows of them suffice
    final int outwardRows = wide ? 2 : 3;
    double rowPitch = wide ? 62 : 66;
    int rowsOf(List<ServiceNode> list, int cols) => math.max(1, (list.length / cols).ceil());
    final bool hasLake = estate.lake != null && estate.lake!.buckets.isNotEmpty;
    final int lakeCols = math.max(2, ((backW - 24 - _strataRoom) / 82).floor());
    bool isLake(String f) => hasLake && f == LakeWorkspace.namespace;

    // Which side a field's drawn lines meet it from: the edge's (its tunnels') on the left; the
    // bus's and other fields' across the cluster. A lookup is not drawn as a crossing, and the
    // wells hold their own traffic.
    final Map<String, ({bool edge, bool across})> reach = {
      for (final f in byField.keys)
        f: () {
          final Set<String> ids = {for (final m in byField[f]!) m.id};
          bool edge = false, across = false;
          for (final (from, to, kind) in links) {
            final String? other = ids.contains(from) ? to : ids.contains(to) ? from : null;
            final ServiceNode? o = other == null || ids.contains(other) || kind == FlowKind.lookup ? null : byId[other];
            if (o == null) continue;
            if (o.group == 'edge') {
              edge = true;
            } else if (o == bus || !wells.contains(fieldOf(o))) {
              across = true;
            }
          }
          return (edge: edge, across: across);
        }(),
    };

    /// Where each member sits on a field's grid (row, column): who traffic enters first in the
    /// column nearest the edge; who talks across the cluster in the column facing that way; the
    /// rest in flow order, row by row. A member the grid has no room for is left out. Also who is
    /// pinned to their column: the entries and the outward ones, whose lines meet them there.
    (Map<String, (int, int)>, Set<String>) gridOf(String f, int cols, int rows, {required bool facesRight}) {
      final List<ServiceNode> members = _ordered(byField[f]!, estate.edges);
      final Set<String> ids = {for (final m in members) m.id};
      // A link counts when its line is drawn: not a lookup, not into the platform's wells.
      bool linkedOutside(ServiceNode m, {required bool entry}) {
        for (final (from, to, kind) in links) {
          final String? other = from == m.id ? to : to == m.id ? from : null;
          if (other == null || ids.contains(other) || kind == FlowKind.lookup) continue;
          final ServiceNode? o = byId[other];
          if (o != null && o != bus && wells.contains(fieldOf(o))) continue;
          final bool fromEdge = o?.group == 'edge';
          if (entry == fromEdge) return true;
        }
        return false;
      }

      final List<ServiceNode> entries = [for (final m in members) if (linkedOutside(m, entry: true)) m];
      final List<ServiceNode> outward = [for (final m in members) if (!entries.contains(m) && glyphStatusOf(m) != GlyphStatus.idle && linkedOutside(m, entry: false)) m];
      final Map<String, (int, int)> slot = {};
      final Set<(int, int)> taken = {};
      void put(ServiceNode m, (int, int) s) {
        slot[m.id] = s;
        taken.add(s);
      }

      // entries: the column nearest the edge (the left), top down
      for (final (i, m) in entries.indexed) {
        put(m, (i % rows, i ~/ rows));
      }
      // outward: the column facing the rest of the cluster
      int k = 0;
      for (final m in outward) {
        while (k < rows * cols) {
          final int row = k % rows, col = facesRight ? cols - 1 - k ~/ rows : k ~/ rows;
          k++;
          if (!taken.contains((row, col))) {
            put(m, (row, col));
            break;
          }
        }
      }
      // everyone else, in flow order, filling what is left row by row
      final List<(int, int)> free = [for (int row = 0; row < rows; row++) for (int col = 0; col < cols; col++) if (!taken.contains((row, col))) (row, col)];
      int fi = 0;
      for (final m in members) {
        if (slot.containsKey(m.id) || fi >= free.length) continue;
        put(m, free[fi++]);
      }
      slot.removeWhere((_, s) => s.$2 >= cols);
      return (slot, {for (final m in [...entries, ...outward]) m.id});
    }

    /// A field's plan in a column [left] or right of the bus: its grid as few columns across as
    /// keep it as short as the column's full width would (a lane keeps its flow across the
    /// whole lane), and its width at that: the grid's, or its label's beside the Open chip.
    _FieldPlan planOf(String f, {required bool left}) {
      final List<ServiceNode> members = byField[f]!;
      final bool lane = lanes.contains(f), lake = isLake(f);
      final int maxCols = lake ? lakeCols : left ? laneCols : backCols;
      int rows = math.max(rowsOf(members, maxCols), math.min(_outwardCount(f, byField, links, byId, wells), outwardRows));
      var (slot, pinned) = gridOf(f, maxCols, rows, facesRight: left);
      // every member on the grid: a row more while one is left out
      while (slot.length < members.length && rows < members.length) {
        (slot, pinned) = gridOf(f, maxCols, ++rows, facesRight: left);
      }
      if (!lane) {
        for (int c = 1; c < maxCols; c++) {
          final (Map<String, (int, int)>, Set<String>) narrow = gridOf(f, c, rows, facesRight: left);
          if (narrow.$1.length == slot.length) {
            (slot, pinned) = narrow;
            break;
          }
        }
      }
      final int cols = slot.values.fold(0, (a, s) => math.max(a, s.$2 + 1));
      final double grid = math.max(1, cols) * _pitchFor(members) + 24 + (lake ? _strataRoom : 0);
      final double label = _fieldLabel(f, members).length * 6.8 + (members.first.namespace != null ? 86 : 24);
      final ({bool edge, bool across}) seen = reach[f]!;
      return _FieldPlan(
        id: f,
        rows: rows,
        cols: math.max(1, cols),
        slot: slot,
        pinned: pinned,
        width: math.min(left ? laneW : backW, math.max(grid, label)),
        extra: lake ? 40 : 0,
        // lines from the tunnels come in on a lane's left, and lines to the bus leave by its
        // right; right of the bus every line comes in on the left
        anchorLeft: left ? seen.edge : seen.edge || seen.across,
        anchorRight: left && seen.across,
      );
    }

    // A namespace no line crosses into can stand on either side of the bus: on the left, under
    // the lanes, when that makes the board shorter (a namespace and its -lab twin kept together
    // where it costs no more).
    final List<String> loose = [for (final f in backs) if (!reach[f]!.edge && !reach[f]!.across) f];
    final Map<String, _FieldPlan> leftPlan = {for (final f in [...lanes, ...loose]) f: planOf(f, left: true)};
    final Map<String, _FieldPlan> rightPlan = {for (final f in backs) f: planOf(f, left: false)};
    // the fields lines come into start their rows; the loose ones fill in beside them
    List<_FieldPlan> anchoredFirst(Iterable<_FieldPlan> plans) => [...plans.where((p) => p.anchorLeft), ...plans.where((p) => !p.anchorLeft)];
    (List<List<_FieldPlan>>, List<List<_FieldPlan>>) arrange(Set<String> moved) => (
          _pack(anchoredFirst([for (final f in lanes) leftPlan[f]!, for (final f in loose) if (moved.contains(f)) leftPlan[f]!]), laneW),
          _pack(anchoredFirst([for (final f in backs) if (!moved.contains(f)) rightPlan[f]!]), backW),
        );
    double contentHeight((List<List<_FieldPlan>>, List<List<_FieldPlan>>) a, double pitch) => math.max(_packedHeight(a.$1, pitch), _packedHeight(a.$2, pitch));
    final int wellCount = {for (final f in wells) f.startsWith('arc-') ? 'arc' : f}.length;
    // The board is as tall as its namespaces need, however many there are. The classic board keeps
    // its 660 (fields above the wells' band) and a wide one its 700 while the rows, closing up to
    // 50 apart, still fit; past that the board grows rather than clamp a field into the band.
    const double classicRoom = 660 - 82 - 12 - _top, wideRoom = 700 - 22 - _top;
    // what the board is as tall as anyway: the classic 660, or the wells' column
    final double floor = wide ? math.max(460 - _top - 22, 70 + 58.0 * math.max(1, wellCount)) : classicRoom;
    String family(String f) => f.replaceFirst(RegExp(r'-(lab|prod|dev|staging)$'), '');
    var best = arrange(const {});
    double bestScore = double.infinity;
    // every split of up to eight loose namespaces (256, at every read); past that, the first n
    const int exhaustive = 8;
    final int options = loose.length <= exhaustive ? 1 << loose.length : loose.length + 1;
    for (int o = 0; o < options; o++) {
      final Set<String> moved = {for (final (i, f) in loose.indexed) if (loose.length <= exhaustive ? (o >> i) & 1 == 1 : i < o) f};
      final a = arrange(moved);
      final Set<String> leftFamilies = {for (final f in [...lanes, ...moved]) family(f)};
      final int splits = {for (final f in backs) if (!moved.contains(f)) family(f)}.where(leftFamilies.contains).length;
      final double score = math.max(contentHeight(a, rowPitch), floor) + splits * 40 + moved.length;
      if (score < bestScore) {
        best = a;
        bestScore = score;
      }
    }
    while (rowPitch > 50 && contentHeight(best, rowPitch) > (wide ? wideRoom : classicRoom)) {
      rowPitch -= 2;
    }
    final double height = wide
        ? math.max(460.0, math.max(contentHeight(best, rowPitch), 70 + 58.0 * math.max(1, wellCount)) + _top + 22)
        : math.max(660.0, contentHeight(best, rowPitch) + _top + 12 + 82);
    final double bandTop = height - 82, bandBottom = height - 24;
    final double laneBottom = wide ? height - 22 : bandTop - 12;
    final double r = rowPitch >= 62 ? 13 : 11;

    /// Places a field's members on its grid, the grid centred in the field: across, at the
    /// field's pitch up to [_maxPitch]; down, in the room under the label (beside the lake's
    /// strata in the lake).
    void placeField(_FieldPlan p, Rect rect) {
      final String f = p.id;
      final List<ServiceNode> members = byField[f]!;
      final bool lane = lanes.contains(f);
      final double contentRight = isLake(f) ? _strataRoom : 0;
      final double usable = rect.width - 24 - contentRight;
      final double pitch = math.min(usable / p.cols, _maxPitch);
      final double x0 = rect.left + 12 + (usable - pitch * p.cols) / 2;
      final double y0 = rect.top + 30 + (rect.height - 34 - rowPitch * p.rows) / 2;
      // a short row centres too, unless a line meets one of its members at its column
      final Map<int, int> inRow = {};
      final Set<int> pinnedRows = {};
      for (final MapEntry(key: id, value: s) in p.slot.entries) {
        inRow[s.$1] = (inRow[s.$1] ?? 0) + 1;
        if (p.pinned.contains(id)) pinnedRows.add(s.$1);
      }
      for (final m in members) {
        final (int, int)? s = p.slot[m.id];
        if (s == null) continue;
        final double dx = pinnedRows.contains(s.$1) ? 0 : (p.cols - inRow[s.$1]!) * pitch / 2;
        glyphs.add(_glyphFor(m, Offset(x0 + dx + pitch * (s.$2 + 0.5), y0 + rowPitch * (s.$1 + 0.5) - 2), r));
        fieldOfGlyph[m.id] = f;
      }
      final Color fill = !lane ? LivePalette.field : switch (members.first.env) { 'prod' => LivePalette.fieldProd, 'lab' => LivePalette.fieldLab, _ => LivePalette.fieldOps };
      fields.add(SceneField(id: f, label: _fieldLabel(f, members), rect: rect, fill: fill, ns: members.first.namespace, fenced: lane, openable: members.first.namespace != null));
      if (isLake(f)) strata.addAll(_strata(estate, Rect.fromLTWH(rect.right - 184, rect.top + 26, 172, rect.height - 34)));
    }

    /// Lays a column's rows down from the top: a row as tall as its tallest field, its fields
    /// sharing what the row has spare in proportion to their widths, so every row is full.
    void placeColumn(List<List<_FieldPlan>> rows, double x, double width) {
      double y = _top;
      for (final row in rows) {
        final double h = _rowHeight(row, rowPitch);
        final double natural = row.fold<double>(0, (s, p) => s + p.width);
        final double spare = width - natural - (row.length - 1) * _fieldGap;
        double at = x;
        for (final (i, p) in row.indexed) {
          final double w = i == row.length - 1 ? x + width - at : p.width + spare * p.width / natural;
          placeField(p, Rect.fromLTWH(at, y, w, h));
          at += w + _fieldGap;
        }
        y += h + _fieldGap;
      }
    }

    placeColumn(best.$1, _laneX, laneW);
    placeColumn(best.$2, backX, backW);
    final List<String> leftFields = [for (final row in best.$1) for (final p in row) p.id];
    final List<String> rightFields = [for (final row in best.$2) for (final p in row) p.id];

    // ---- the bus ----
    SceneTube? tube;
    if (bus != null) {
      tube = SceneTube(rect: Rect.fromLTRB(tubeX, _top, tubeX + _tubeW, laneBottom), label: _tubeLabel(bus), sat: bus.reading.satKnown ? bus.reading.sat : null, id: bus.id, rate: bus.reading.thrKnown ? bus.reading.thr : null);
      glyphs.add(SceneGlyph(id: bus.id, kind: GlyphKind.queue, center: Offset(tubeX + _tubeW / 2, _top + 18), radius: 10, sat: bus.reading.satKnown ? bus.reading.sat : null, status: glyphStatusOf(bus), node: bus, pods: _pods(bus)));
    }

    // ---- the platform's wells along the foot ----
    final Rect band = wide ? Rect.fromLTRB(right - wellColW, _top, right, laneBottom) : Rect.fromLTRB(_laneX, bandTop, backX + backW, bandBottom);
    final Map<String, List<ServiceNode>> wellMembers = {};
    for (final f in wells) {
      wellMembers.putIfAbsent(f.startsWith('arc-') ? 'arc' : f, () => []).addAll(byField[f]!);
    }
    final List<String> wellKeys = wellMembers.keys.toList();
    // wide: a column under its label, the wells centred in the room left with one even pitch
    // (as much space above the first as below the last); classic: a band along the foot
    const double labelRoom = 44;
    final int nWells = math.max(1, wellKeys.length);
    final double wellPitch = wide ? math.min(96, (band.height - labelRoom - 8) / nWells) : (band.width - 110) / nWells;
    final double wellTop = band.top + labelRoom + (band.height - labelRoom - 8 - wellPitch * nWells) / 2;
    final double wellR = wide ? 13 : 11;
    for (final (i, key) in wellKeys.indexed) {
      final List<ServiceNode> members = wellMembers[key]!;
      final String id = 'well:$key';
      for (final m in members) {
        wellOf[m.id] = id;
      }
      final GlyphStatus worst = members.map(glyphStatusOf).fold(GlyphStatus.ok, _worse);
      glyphs.add(SceneGlyph(
        id: id,
        kind: _wellKind(key),
        // the glyph sits a little above its slot's middle: its label hangs under it
        center: wide ? Offset(band.center.dx, wellTop + wellPitch * (i + 0.5) - 8) : Offset(band.left + 100 + wellPitch * (i + 0.5), band.top + 21),
        radius: wellR,
        label: key == 'arc' ? 'runners' : key,
        status: worst == GlyphStatus.idle ? GlyphStatus.ok : worst,
        count: members.length,
        pods: [for (final m in members) ..._pods(m)].take(6).toList(),
        node: members.first,
        selectable: false,
      ));
    }
    if (wellKeys.isNotEmpty) {
      texts.add(SceneText(Offset(band.left + 12, band.top + 18), 'PLATFORM', style: SceneTextStyle.fieldLabel));
      texts.add(SceneText(Offset(band.left + 12, band.top + 31), 'SHARED', style: SceneTextStyle.fieldLabel));
    }

    // ---- the edge: the zone and the tunnels, each level with the gate it feeds ----
    final Map<String, double> gateY = {};
    for (final e in estate.edges) {
      if (!tunnels.contains(e.from)) continue;
      final SceneGlyph? to = glyphs.where((g) => g.id == e.to).firstOrNull;
      if (to != null) gateY.putIfAbsent(e.from, () => to.center.dy);
    }
    double nextY = _top + 70;
    final ServiceNode? zone = edgeNodes.where((n) => !n.id.startsWith('tunnel:')).firstOrNull;
    if (zone != null) glyphs.add(SceneGlyph(id: zone.id, kind: GlyphKind.zone, center: const Offset(64, _top + 10), radius: 11, node: zone, status: glyphStatusOf(zone)));
    for (final id in tunnels) {
      final ServiceNode n = byId[id]!;
      final double ty = gateY[id] ?? (nextY += 70);
      glyphs.add(SceneGlyph(id: id, kind: GlyphKind.tunnel, center: Offset(64, ty), radius: 13, label: n.name.replaceFirst('quantlay-', ''), node: n, status: glyphStatusOf(n)));
    }
    if (zone != null && tunnels.isNotEmpty) {
      final double last = glyphs.where((g) => tunnels.contains(g.id)).map((g) => g.center.dy).fold(0, math.max);
      flows.add(SceneFlow(from: zone.id, to: tunnels.last, kind: FlowKind.lookup, points: [const Offset(64, _top + 22), Offset(64, last - 14)]));
    }
    texts.add(SceneText(Offset(64, laneBottom - 2), 'EDGE', style: SceneTextStyle.caption, align: TextAlign.center));
    if (zone != null) texts.add(SceneText(Offset(64, laneBottom + 12), zone.name, style: SceneTextStyle.caption, align: TextAlign.center));

    // ---- the cluster's heavy border and its label ----
    final Rect cluster = Rect.fromLTRB(118, 18, width - 12, height - 10);
    final List<K8sNode> k8s = estate.k8sNodeList;
    final String version = k8s.map((n) => n.version).whereType<String>().firstOrNull?.split('+').first ?? '';
    texts.add(SceneText(Offset(cluster.left + 16, cluster.top + 18), fixtures ? 'THE ESTATE · FIXTURES' : k8s.isEmpty ? 'K3S · CLUSTER' : 'K3S · ${k8s.length} SERVERS${version.isEmpty ? '' : ' · $version'}', style: SceneTextStyle.clusterLabel));

    // ---- lines ----
    final Map<String, SceneGlyph> at = {for (final g in glyphs) g.id: g};
    final Map<String, Rect> fieldRect = {for (final f in fields) f.id: f.rect};
    String? onMap(String id) => at.containsKey(id) ? id : wellOf[id];
    final Set<String> drawn = {};
    int laneTrack = 0, backTrack = 0;
    for (final (from, to, kind) in links) {
      if (from == zone?.id) continue;
      final String? a = onMap(from), b = onMap(to);
      if (a == null || b == null || a == b) continue;
      if (a.startsWith('well:') || b.startsWith('well:')) continue; // the wells hold their own traffic
      if (!drawn.add('$a>$b')) continue;
      final SceneGlyph ga = at[a]!, gb = at[b]!;
      final FlowKind k = kind == FlowKind.request && gb.kind == GlyphKind.engine ? FlowKind.inference : kind;
      final String? fa = fieldOfGlyph[a], fb = fieldOfGlyph[b];
      // by the column each field stands in (a loose namespace may stand left of the bus)
      final bool aLane = fa != null && leftFields.contains(fa), bLane = fb != null && leftFields.contains(fb);
      final bool aBack = fa != null && rightFields.contains(fa), bBack = fb != null && rightFields.contains(fb);
      List<Offset> pts;
      if (tube != null && (a == tube.id || b == tube.id)) {
        pts = _toTube(a == tube.id ? gb : ga, tube, inbound: a == tube.id);
      } else if (fa != null && fa == fb) {
        pts = _within(ga, gb);
      } else if (aLane && (bBack || bLane)) {
        final double x = (tube?.rect.left ?? backX) - 6 - (laneTrack++ % 4) * 3.5;
        final Offset start = ga.center + Offset(ga.radius + 5, 0);
        final Offset end = bLane ? gb.center + Offset(gb.radius + 5, 0) : gb.center - Offset(gb.radius + 5, 0);
        pts = orthoRoute([start, Offset(x, start.dy), Offset(x, end.dy), end]);
      } else if (aBack && (bLane || bBack)) {
        final double x = (tube?.rect.right ?? backX) + 6 + (backTrack++ % 4) * 3.5;
        final Offset start = ga.center - Offset(ga.radius + 5, 0);
        final Offset end = bBack ? gb.center - Offset(gb.radius + 5, 0) : gb.center + Offset(gb.radius + 5, 0);
        pts = orthoRoute([start, Offset(x, start.dy), Offset(x, end.dy), end]);
      } else {
        final Offset d = gb.center - ga.center;
        final double s = d.dx >= 0 ? 1 : -1;
        pts = hCurve(ga.center + Offset(s * (ga.radius + 5), 0), gb.center - Offset(s * (gb.radius + 5), 0));
      }
      if (pts.length < 2) continue;
      flows.add(SceneFlow(from: a, to: b, kind: k, points: pts, phase: ('$a>$b'.hashCode % 97) / 97, bursty: a == tube?.id, rate: rates.of(from, to, k)));
    }

    // ---- messages the whole way across the bus ----
    // A message rides from its publisher into the tube, along it to a subscriber's level, and out
    // to the subscriber: the dots on the tube are messages crossing, not decoration. The bus
    // measures what comes in, not who sends what to whom, so (as the lines' own rates have it)
    // each publisher's share is split evenly among the subscribers.
    final List<SceneFlow> transits = [];
    if (tube != null) {
      final String busId = tube.id!;
      final List<SceneFlow> into = [for (final fl in flows) if (fl.kind == FlowKind.message && fl.to == busId) fl];
      final List<SceneFlow> outOf = [for (final fl in flows) if (fl.kind == FlowKind.message && fl.from == busId) fl];
      if (into.isNotEmpty && outOf.isNotEmpty) {
        final double x = tube.rect.center.dx;
        for (final a in into) {
          for (final b in outOf) {
            transits.add(SceneFlow(
              from: a.from,
              to: b.to,
              kind: FlowKind.message,
              points: [...a.points, Offset(x, a.points.last.dy), Offset(x, b.points.first.dy), ...b.points],
              phase: ('${a.from}>${b.to}'.hashCode % 89) / 89,
              rate: a.rate == null ? null : a.rate! / outOf.length,
            ));
          }
        }
        for (final (i, fl) in flows.indexed) {
          if (into.contains(fl) || outOf.contains(fl)) flows[i] = SceneFlow(from: fl.from, to: fl.to, kind: fl.kind, points: fl.points, phase: fl.phase, bursty: fl.bursty, rate: fl.rate, relayed: true);
        }
      }
    }

    // What one dot stands for, kind by kind, at the cluster's top right: the traffic counted.
    final Map<FlowKind, double> units = FlowArt.unitsOf(flows);
    final List<String> perDot = [
      for (final (FlowKind k, String one, String many) in const [(FlowKind.request, 'REQUEST', 'REQUESTS'), (FlowKind.inference, 'ANSWER', 'ANSWERS'), (FlowKind.message, 'MESSAGE', 'MESSAGES')])
        if (units[k] case final double u) u == 1 ? '1 $one' : '${_count(u)} $many',
    ];
    if (perDot.isNotEmpty) texts.add(SceneText(Offset(cluster.right - 18, cluster.top + 18), 'ONE DOT = ${perDot.join(' · ')}', style: SceneTextStyle.caption, align: TextAlign.right));

    // The fences open where the tunnels' traffic enters.
    final List<SceneField> fenced = [
      for (final f in fields)
        SceneField(
          id: f.id,
          label: f.label,
          rect: f.rect,
          fill: f.fill,
          ns: f.ns,
          fenced: f.fenced,
          openable: f.openable,
          fenceGates: [for (final fl in flows) if (tunnels.contains(fl.from) && fieldRect[f.id]!.contains(fl.points.last)) fl.points.last.dy],
        ),
    ];

    return Scene(size: Size(width, height), fields: fenced, glyphs: glyphs, flows: flows, transits: transits, tube: tube, strata: strata, texts: texts, cluster: cluster, bandRect: wellKeys.isEmpty ? null : band);
  }

  /// A field's column pitch: its longest name (Archivo runs about 5.3 a letter at 10.5) and room
  /// to breathe, within 64 to 96.
  static double _pitchFor(List<ServiceNode> members) => (members.map((m) => shortName(m.name).length).fold(0, math.max) * 5.3 + 14).clamp(64.0, 96.0);

  /// Fields packed into rows [width] across, in order: a row takes the next fields that fit
  /// beside it, except that nothing stands left of a field lines come into from the left
  /// (it starts a row) or right of one lines leave from on the right (it ends one).
  static List<List<_FieldPlan>> _pack(List<_FieldPlan> plans, double width) {
    final List<_FieldPlan> rest = [...plans];
    final List<List<_FieldPlan>> rows = [];
    while (rest.isNotEmpty) {
      final List<_FieldPlan> row = [rest.removeAt(0)];
      double used = row.first.width;
      for (int i = 0; i < rest.length && !row.last.anchorRight;) {
        final _FieldPlan p = rest[i];
        if (!p.anchorLeft && used + _fieldGap + p.width <= width + 0.5) {
          row.add(rest.removeAt(i));
          used += _fieldGap + p.width;
        } else {
          i++;
        }
      }
      rows.add(row);
    }
    return rows;
  }

  /// A row of fields is as tall as its tallest: the label, its grid's rows, the lake's strata.
  static double _rowHeight(List<_FieldPlan> row, double pitch) => row.fold(0, (h, p) => math.max(h, 30 + p.rows * pitch + 4 + p.extra));

  static double _packedHeight(List<List<_FieldPlan>> rows, double pitch) => rows.fold<double>(0, (s, row) => s + _rowHeight(row, pitch)) + math.max(0, rows.length - 1) * _fieldGap;

  /// How many of a field's members talk across the cluster (drawn lines only).
  static int _outwardCount(String f, Map<String, List<ServiceNode>> byField, List<(String, String, FlowKind)> links, Map<String, ServiceNode> byId, List<String> wells) {
    final Set<String> ids = {for (final m in byField[f]!) m.id};
    int n = 0;
    for (final m in byField[f]!) {
      if (glyphStatusOf(m) == GlyphStatus.idle) continue;
      final bool out = links.any((l) {
        final String? other = l.$1 == m.id ? l.$2 : l.$2 == m.id ? l.$1 : null;
        if (other == null || ids.contains(other) || l.$3 == FlowKind.lookup) return false;
        final ServiceNode? o = byId[other];
        if (o == null || o.group == 'edge') return false;
        if (o.id == 'nats' || (o.type.toUpperCase() == 'QUEUE' && o.name.toLowerCase() == 'nats')) return true;
        return !wells.contains(o.namespace ?? o.group);
      });
      if (out) n++;
    }
    return n;
  }

  /// Two glyphs in one field: neighbours on a row meet straight; a longer reach along a row arcs
  /// over the glyphs between; others meet in an S beside their labels.
  static List<Offset> _within(SceneGlyph a, SceneGlyph b) {
    final Offset d = b.center - a.center;
    if (d.dy.abs() < 2) {
      final double s = d.dx >= 0 ? 1 : -1;
      if (d.dx.abs() > (a.radius + b.radius) * 4.2) {
        // over the glyphs between: leave from the top, arc, come down on the far one
        final Offset p0 = a.center + Offset(s * a.radius * 0.5, -a.radius - 4), p2 = b.center + Offset(-s * b.radius * 0.5, -b.radius - 4);
        final Offset c = Offset((p0.dx + p2.dx) / 2, math.min(p0.dy, p2.dy) - 22);
        return [for (int i = 0; i <= 20; i++) () {
          final double t = i / 20, u = 1 - t;
          return p0 * (u * u) + c * (2 * u * t) + p2 * (t * t);
        }()];
      }
      return [a.center + Offset(s * (a.radius + 5), 0), b.center - Offset(s * (b.radius + 5), 0)];
    }
    if (d.dx.abs() >= d.dy.abs() * 0.6) {
      final double s = d.dx >= 0 ? 1 : -1;
      return hCurve(a.center + Offset(s * (a.radius + 5), 0), b.center - Offset(s * (b.radius + 5), 0));
    }
    final double s = d.dy >= 0 ? 1 : -1;
    return vCurve(a.center + Offset(a.radius * 0.75, s * (a.radius * 0.7 + 5)), b.center + Offset(b.radius * 0.75, -s * (b.radius * 0.7 + 5)));
  }

  /// A glyph to or from the bus: level to the tube's facing side.
  static List<Offset> _toTube(SceneGlyph g, SceneTube tube, {required bool inbound}) {
    final bool left = g.center.dx < tube.rect.left;
    final double x = left ? tube.rect.left : tube.rect.right;
    final Offset side = g.center + Offset((left ? 1 : -1) * (g.radius + 5), 0);
    final double y = g.center.dy.clamp(tube.rect.top + 34, tube.rect.bottom - 8);
    final List<Offset> pts = (y - g.center.dy).abs() < 1 ? [side, Offset(x, y)] : hCurve(side, Offset(x, y), steps: 16);
    return inbound ? pts.reversed.toList() : pts;
  }

  static List<ServiceNode> ordered(List<ServiceNode> members, List<MapEdge> edges) => _ordered(members, edges);

  /// A field's members in the order traffic meets them: the entry first, then along the
  /// requests, then the rest by kind and name; idle ones last.
  static List<ServiceNode> _ordered(List<ServiceNode> members, List<MapEdge> edges) {
    final Set<String> ids = {for (final m in members) m.id};
    final List<String> order = [];
    final List<String> queue = [for (final e in edges) if (ids.contains(e.to) && !ids.contains(e.from) && e.kind == 'traffic') e.to];
    while (queue.isNotEmpty) {
      final String id = queue.removeAt(0);
      if (order.contains(id)) continue;
      order.add(id);
      for (final e in edges) {
        if (e.from == id && ids.contains(e.to) && !order.contains(e.to)) queue.add(e.to);
      }
      for (final (from, to, _) in knownFlows) {
        if (from == id && ids.contains(to) && !order.contains(to)) queue.add(to);
      }
    }
    int rank(ServiceNode n) {
      if (glyphStatusOf(n) == GlyphStatus.idle) return 9;
      return switch (glyphKindOf(n)) {
        GlyphKind.gate => 0,
        GlyphKind.basin || GlyphKind.engine || GlyphKind.orchestrator => 1,
        GlyphKind.db || GlyphKind.store || GlyphKind.queue => 2,
        GlyphKind.watcher => 3,
        GlyphKind.poller => 4,
        _ => 5,
      };
    }

    final List<ServiceNode> rest = [for (final m in members) if (!order.contains(m.id)) m]..sort((a, b) => rank(a) != rank(b) ? rank(a).compareTo(rank(b)) : a.name.compareTo(b.name));
    final List<ServiceNode> inOrder = [for (final id in order) members.firstWhere((m) => m.id == id)]
      ..sort((a, b) => (glyphStatusOf(a) == GlyphStatus.idle ? 1 : 0).compareTo(glyphStatusOf(b) == GlyphStatus.idle ? 1 : 0));
    return [...inOrder, ...rest];
  }

  static SceneGlyph glyphFor(ServiceNode n, Offset c, double r) => _glyphFor(n, c, r);

  static SceneGlyph _glyphFor(ServiceNode n, Offset c, double r) {
    final GlyphKind kind = glyphKindOf(n);
    final GlyphStatus status = glyphStatusOf(n);
    return SceneGlyph(
      id: n.id,
      kind: kind,
      center: c,
      radius: r,
      label: shortName(n.name),
      reading: glyphReading(n),
      sat: n.reading.satKnown && kind != GlyphKind.engine ? n.reading.sat : null,
      pods: _pods(n),
      status: status,
      breathe: status != GlyphStatus.idle && (kind == GlyphKind.basin || kind == GlyphKind.gate),
      node: n,
    );
  }

  static List<int> _pods(ServiceNode n) => [for (final p in n.pods ?? const <MapPod>[]) EstateData.k8sNodes.indexWhere((k) => k.name == p.node).clamp(0, 9)];

  /// A service's name as the map prints it: the namespace's own prefixes dropped.
  static String shortName(String name) {
    String s = name;
    for (final (String a, String b) in const [
      ('dagster-dagster-', ''),
      ('dagster-', ''),
      ('quantlay-live-', 'live-'),
      ('external-secrets-', 'eso-'),
      ('external-secrets', 'eso'),
      ('kube-state-metrics', 'kube-state'),
      ('cloudflared-platform', 'cloudflared'),
      ('quantlay-sealer', 'sealer'),
      ('quantlay-scenario', 'scenario'),
      ('estate-operator', 'operator'),
      ('estate-console', 'console'),
      ('local-path-provisioner', 'local-path'),
      ('linkerd-', ''),
    ]) {
      if (s.startsWith(a)) {
        s = b + s.substring(a.length);
        break;
      }
    }
    return s.length > 15 ? '${s.substring(0, 14)}…' : s;
  }

  static String _fieldLabel(String f, List<ServiceNode> members) {
    if (f == 'llm') return 'LLM · vLLM';
    if (f == 'ml') return 'ML · DAGSTER';
    if (f == 'quantlay-ops') return 'QUANTLAY-OPS · PLATFORM';
    final String env = members.first.env;
    final String up = f.toUpperCase();
    if (env == 'prod' || env == 'lab') return '$up · ${env.toUpperCase()}';
    return up;
  }

  /// A dot's worth as the caption prints it: 20, 2.5 k, 1 M.
  static String _count(double n) => n >= 1e6 ? '${_trim(n / 1e6)} M' : n >= 1e4 ? '${_trim(n / 1e3)} k' : _trim(n);
  static String _trim(double n) => n == n.roundToDouble() ? n.round().toString() : n.toStringAsFixed(1);

  static String _tubeLabel(ServiceNode bus) {
    final String? r = glyphReading(bus);
    return r == null ? 'NATS' : 'NATS · ${r.toUpperCase()}';
  }

  static GlyphKind _wellKind(String key) => switch (key) {
        'kube-system' => GlyphKind.db,
        'linkerd' => GlyphKind.identity,
        'flux-system' => GlyphKind.reconciler,
        'arc' => GlyphKind.builder,
        'shared-services' => GlyphKind.vault,
        'infra' => GlyphKind.registry,
        _ => GlyphKind.basin,
      };

  static GlyphStatus _worse(GlyphStatus a, GlyphStatus b) {
    int w(GlyphStatus s) => switch (s) { GlyphStatus.fail => 3, GlyphStatus.warn => 2, GlyphStatus.ok => 1, GlyphStatus.idle => 0 };
    return w(a) >= w(b) ? a : b;
  }

  /// The lake as layers: gold on top, silver, bronze at the bottom; thickness grows with what
  /// each holds; fresh deposits glow.
  /// The lake's buckets as layers, gold over silver over bronze. Only the buckets that hold
  /// something: an empty one joins when its first write lands. Each is as tall as its bytes
  /// suggest within 24 to 40, with one even gap between them; the stack starts at the top.
  static List<StratumBand> _strata(Estate estate, Rect r) {
    final List<LakeBucket> buckets = [for (final b in estate.lake!.buckets) if (!b.empty) b];
    if (buckets.isEmpty) return [StratumBand(label: 'THE LAKE · EMPTY', rect: Rect.fromLTWH(r.left, r.top, r.width, 28), fill: LivePalette.silver, hatched: true)];
    int rank(String name) => name.startsWith('gold') ? 0 : name.startsWith('silver') ? 1 : name.startsWith('bronze') ? 2 : 3;
    final List<LakeBucket> ordered = [...buckets]..sort((a, b) => rank(a.name) != rank(b.name) ? rank(a.name).compareTo(rank(b.name)) : a.name.compareTo(b.name));
    final DateTime? readAt = DateTime.tryParse(estate.at);
    final double? nowSeconds = readAt == null ? null : readAt.millisecondsSinceEpoch / 1000;
    const double gap = 6;
    final List<double> weights = [for (final b in ordered) 1 + math.log(1 + (b.bytes ?? 0) / 1e6)];
    final double heaviest = weights.fold(0, math.max);
    List<double> heights = [for (final w in weights) 24 + 16 * w / heaviest];
    // a stack taller than the room shrinks evenly, never under 16
    final double need = heights.fold<double>(0, (a, h) => a + h) + gap * (ordered.length - 1);
    if (need > r.height) {
      final double k = (r.height - gap * (ordered.length - 1)) / heights.fold<double>(0, (a, h) => a + h);
      heights = [for (final h in heights) math.max(16, h * k)];
    }
    final List<StratumBand> out = [];
    double y = r.top;
    for (final (i, b) in ordered.indexed) {
      final Color fill = b.name.startsWith('gold') ? LivePalette.gold : b.name.startsWith('bronze') ? LivePalette.bronze : LivePalette.silver;
      final double? fresh = b.lastWrite == null || nowSeconds == null ? null : (nowSeconds - b.lastWrite!) / 60;
      out.add(StratumBand(label: '${b.name.toUpperCase()} · ${bytesWords(b.bytes)}', rect: Rect.fromLTWH(r.left, y, r.width, heights[i]), fill: fill, freshMinutes: fresh));
      y += heights[i] + gap;
    }
    return out;
  }
}

/// A field as one column would hold it: its grid (each member's row and column), how many rows
/// and columns that takes, the width it needs, and the sides lines meet it on.
class _FieldPlan {
  const _FieldPlan({required this.id, required this.rows, required this.cols, required this.slot, required this.pinned, required this.width, required this.extra, required this.anchorLeft, required this.anchorRight});
  final String id;
  final int rows;
  final int cols;
  final Map<String, (int, int)> slot;

  /// The members a line meets at their column (the entries, the outward ones): their rows keep
  /// the grid; any other short row is centred.
  final Set<String> pinned;
  final double width;

  /// Height past the grid's (the lake's strata).
  final double extra;

  /// Lines come in on its left: nothing may stand left of it in its row.
  final bool anchorLeft;

  /// Lines leave on its right: nothing may stand right of it in its row.
  final bool anchorRight;
}
