import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../model/estate_data.dart';
import 'geometry.dart';
import 'palette.dart';

/// What a resource does to the flow — the glyph's icon.
enum GlyphKind {
  gate('Gate', 'lets the outside in'),
  tunnel('Tunnel', 'the edge end of a way in'),
  basin('Service', 'a basin requests end in'),
  engine('Engine', 'a GPU arm; a pulse per answer'),
  queue('Queue', 'holds messages, then lets go'),
  store('Store', 'lets data settle in layers'),
  db('Database', 'keeps what it is given'),
  orchestrator('Orchestrator', 'runs work on a schedule'),
  poller('Poller', 'wells up on a clock'),
  reconciler('Reconciler', 'pulls the cluster back to git'),
  builder('Builder', 'presses code into images'),
  registry('Registry', 'shelves the images'),
  vault('Vault', 'hands out secrets'),
  secret('Secret sync', 'carries a secret to a pod'),
  lookup('Lookup', 'turns a name back as an answer'),
  identity('Identity', 'signs every hop'),
  watcher('Watcher', 'reads, never writes'),
  zone('Zone', 'the names the world resolves'),
  run('Run', 'one run of a job');

  const GlyphKind(this.label, this.does);
  final String label;
  final String does;
}

/// A glyph's health, carried by its container shape.
enum GlyphStatus { ok, warn, fail, idle }

/// The status morph's targets: lobe amplitude, lobe sharpness, pill amount.
(double, double, double) morphOf(GlyphStatus s) => switch (s) {
      GlyphStatus.ok => (0, 2, 0),
      GlyphStatus.warn => (0.085, 1.4, 0),
      GlyphStatus.fail => (0.24, 5, 0),
      GlyphStatus.idle => (0, 2, 1),
    };

Color statusStroke(GlyphStatus s) => switch (s) {
      GlyphStatus.ok => LivePalette.ink,
      GlyphStatus.warn => LivePalette.brass,
      GlyphStatus.fail => LivePalette.ember,
      GlyphStatus.idle => LivePalette.muted,
    };

Color statusFill(GlyphStatus s) => switch (s) {
      GlyphStatus.ok => LivePalette.white,
      GlyphStatus.warn => LivePalette.brassSoft,
      GlyphStatus.fail => LivePalette.emberSoft,
      GlyphStatus.idle => LivePalette.paper,
    };

/// The glyph kind for a node of the estate: by what it does to traffic.
GlyphKind glyphKindOf(ServiceNode n) {
  final String id = n.id.toLowerCase(), name = n.name.toLowerCase(), type = n.type.toUpperCase();
  final String headline = n.reading.headline?.$1.toLowerCase() ?? '';
  if (id.startsWith('tunnel:')) return GlyphKind.tunnel;
  if (n.group == 'edge') return GlyphKind.zone;
  if (name.contains('cloudflared') || id == 'cf') return GlyphKind.gate;
  if (name.contains('dagster') && !name.contains('postgres')) return GlyphKind.orchestrator;
  if (name.contains('openbao') && !name.contains('snapshot')) return GlyphKind.vault;
  if (name.contains('external-secrets')) return GlyphKind.secret;
  if (name.contains('registry') || id == 'reg') return GlyphKind.registry;
  if (name.contains('buildkit') || name.contains('arc-') || name.contains('runner')) return GlyphKind.builder;
  if (n.group == 'ns:flux-system' || name.contains('flux')) return GlyphKind.reconciler;
  if (n.namespace == 'llm' || id == 'omni' || id == 'lightning') return GlyphKind.engine;
  if (headline == 'last run' || (n.kind ?? '').toLowerCase() == 'cronjob' || name.contains('poller') || name.contains('sealer') || name.contains('dump') || name.contains('snapshot')) {
    return name.contains('quantmodel') ? GlyphKind.basin : GlyphKind.poller;
  }
  if (type == 'QUEUE') return GlyphKind.queue;
  if (type == 'DNS') return GlyphKind.lookup;
  if (type == 'DATABASE') return GlyphKind.db;
  if (type == 'IDENTITY') return GlyphKind.identity;
  if (type == 'OBJECT STORE' || type.contains('STORAGE')) return GlyphKind.store;
  if (type == 'DATA PLATFORM') return GlyphKind.watcher;
  if (type.contains('BALANC')) return GlyphKind.gate;
  return GlyphKind.basin;
}

/// The glyph status for a node: alerting nodes are at least degraded.
GlyphStatus glyphStatusOf(ServiceNode n) {
  final String s = n.status.toUpperCase();
  // an arm that gave its node to the refit rests, like an idle one, until the room is back
  if (s == 'IDLE' || s == 'YIELDED' || (n.instances == 0 && (n.pods?.isEmpty ?? true) && !n.id.startsWith('tunnel:') && n.group != 'edge')) return GlyphStatus.idle;
  return switch (n.statusKind) {
    // a deploy coming up is no failure: its halo (the map's deploy halo, STARTING) says it is on its way
    'starting' => GlyphStatus.ok,
    'failing' => GlyphStatus.fail,
    'degraded' => GlyphStatus.warn,
    _ => n.alerting ? GlyphStatus.warn : GlyphStatus.ok,
  };
}

/// The one reading worth printing beside a glyph, short.
String? glyphReading(ServiceNode n) {
  final (String, String)? h = n.reading.headline;
  if (h == null) return null;
  final String label = h.$1.toLowerCase(), value = h.$2;
  if (label == 'mem') return null; // the ring says it
  if (label == 'rps') {
    final double? v = double.tryParse(value);
    return v == null ? '$value rps' : '${v < 10 ? v.toStringAsFixed(2) : v.toStringAsFixed(0)} rps';
  }
  if (label.contains('p99')) {
    final double? ms = double.tryParse(value);
    if (ms == null) return value;
    return ms >= 1000 ? '${(ms / 1000).toStringAsFixed(1)} s' : '${ms.round()} ms';
  }
  if (label == 'msg/s') return '$value msg/s';
  if (label == 'runs 24h') return '$value runs';
  if (label == 'queued') return null;
  if (label == 'connectors') return null;
  if (label == 'last run') {
    final RegExpMatch? m = RegExp(r'(\d+(?:\.\d+)?)\s*s').firstMatch(value);
    if (m == null) return value.split(' ').first.toLowerCase();
    final double s = double.parse(m.group(1)!);
    return s >= 120 ? '${(s / 60).round()} min' : '${s.round()} s';
  }
  if (label == 'stored') return value.split('·').first.trim();
  final String words = '$value $label';
  return words.length > 14 ? null : words;
}

// ---- icons: unit-space strokes (−1..1), drawn by what the resource does to the flow ----

const Map<GlyphKind, String> _iconStrokes = {
  GlyphKind.gate: 'M-0.55,-0.75 L-0.55,0.75 M0.55,-0.75 L0.55,0.75 M-1,0 L0.95,0 M0.6,-0.32 L0.95,0 L0.6,0.32',
  GlyphKind.tunnel: 'M-0.82,0.62 L-0.82,0 C-0.82,-0.95 0.82,-0.95 0.82,0 L0.82,0.62 M-0.42,0.62 L-0.42,0.1 C-0.42,-0.42 0.42,-0.42 0.42,0.1 L0.42,0.62 M-1,0.62 L1,0.62',
  GlyphKind.basin: 'M-0.85,-0.35 C-0.85,0.75 0.85,0.75 0.85,-0.35 M-0.45,-0.85 L-0.2,0.15 M0.45,-0.85 L0.2,0.15 M0,-0.9 L0,0.2',
  GlyphKind.engine: 'M-0.55,-0.55 L0.55,-0.55 L0.55,0.55 L-0.55,0.55 Z M-0.25,-0.55 L-0.25,-0.85 M0.25,-0.55 L0.25,-0.85 M-0.25,0.55 L-0.25,0.85 M0.25,0.55 L0.25,0.85 M-0.55,-0.22 L-0.85,-0.22 M-0.55,0.22 L-0.85,0.22 M0.55,-0.22 L0.85,-0.22 M0.55,0.22 L0.85,0.22 M-0.36,0.05 L-0.15,0.05 L-0.05,-0.28 L0.08,0.32 L0.18,0.05 L0.36,0.05',
  GlyphKind.queue: 'M-0.95,-0.42 L0.95,-0.42 M-0.95,0.42 L0.95,0.42',
  GlyphKind.store: 'M-0.8,-0.6 L-0.58,0.72 L0.58,0.72 L0.8,-0.6 M-0.69,-0.05 L0.69,-0.05 M-0.62,0.35 L0.62,0.35',
  GlyphKind.db: 'M-0.7,-0.5 C-0.7,-0.85 0.7,-0.85 0.7,-0.5 C0.7,-0.15 -0.7,-0.15 -0.7,-0.5 M-0.7,-0.5 L-0.7,0.5 C-0.7,0.85 0.7,0.85 0.7,0.5 L0.7,-0.5 M-0.7,0 C-0.7,0.35 0.7,0.35 0.7,0',
  GlyphKind.orchestrator: 'M-0.62,0 L0.05,-0.5 M-0.62,0 L0.05,0.5 M0.05,-0.5 L0.68,0 M0.05,0.5 L0.68,0',
  GlyphKind.poller: 'M0,0 L0,-0.42 M0,0 L0.3,0.18',
  GlyphKind.reconciler: 'M0.62,-0.2 C0.5,-0.75 -0.3,-0.85 -0.62,-0.3 M-0.62,0.2 C-0.5,0.75 0.3,0.85 0.62,0.3 M-0.62,-0.3 L-0.7,-0.68 M-0.62,-0.3 L-0.25,-0.32 M0.62,0.3 L0.7,0.68 M0.62,0.3 L0.25,0.32',
  GlyphKind.builder: 'M-0.75,-0.32 L0,-0.68 L0.75,-0.32 L0,0.04 Z M-0.75,0.06 L0,0.42 L0.75,0.06 M-0.75,0.42 L0,0.78 L0.75,0.42',
  GlyphKind.registry: 'M-0.7,-0.7 L-0.08,-0.7 L-0.08,-0.08 L-0.7,-0.08 Z M0.08,-0.7 L0.7,-0.7 L0.7,-0.08 L0.08,-0.08 Z M-0.7,0.08 L-0.08,0.08 L-0.08,0.7 L-0.7,0.7 Z M0.08,0.08 L0.7,0.08 L0.7,0.7 L0.08,0.7 Z',
  GlyphKind.vault: 'M0,0.05 L0,0.4',
  GlyphKind.secret: 'M-0.2,0 L0.85,0 M0.55,0 L0.55,0.32 M0.78,0 L0.78,0.26',
  GlyphKind.lookup: 'M0.75,-0.5 L-0.25,-0.5 C-0.85,-0.5 -0.85,0.5 -0.25,0.5 L0.75,0.5 M0.45,0.22 L0.75,0.5 L0.45,0.78',
  GlyphKind.identity: 'M0,-0.85 L0.72,-0.55 L0.72,0.05 C0.72,0.5 0.35,0.75 0,0.88 C-0.35,0.75 -0.72,0.5 -0.72,0.05 L-0.72,-0.55 Z M-0.3,0.02 L-0.06,0.28 L0.34,-0.2',
  GlyphKind.watcher: 'M-0.85,0.35 L-0.45,-0.05 L-0.12,0.22 L0.25,-0.45 L0.52,-0.1 L0.85,-0.55',
  GlyphKind.zone: 'M-0.8,0 L0.8,0 M0,-0.8 C-0.45,-0.4 -0.45,0.4 0,0.8 C0.45,0.4 0.45,-0.4 0,-0.8',
  GlyphKind.run: 'M-0.3,-0.55 L0.55,0 L-0.3,0.55 Z',
};

/// Circles a few icons add to their strokes: (cx, cy, r) in unit space.
const Map<GlyphKind, List<(double, double, double)>> _iconCircles = {
  GlyphKind.poller: [(0, 0, 0.72)],
  GlyphKind.vault: [(0, 0, 0.75), (0, -0.12, 0.17)],
  GlyphKind.secret: [(-0.5, 0, 0.3)],
  GlyphKind.zone: [(0, 0, 0.8)],
  GlyphKind.orchestrator: [(-0.62, 0, 0.17), (0.05, -0.5, 0.17), (0.05, 0.5, 0.17), (0.68, 0, 0.17)],
  GlyphKind.queue: [(-0.5, 0, 0.13), (0, 0, 0.13), (0.5, 0, 0.13)],
};

final Map<GlyphKind, Path> _unitIcons = {};

/// The kind's icon in unit space (−1..1), parsed once.
Path unitIcon(GlyphKind kind) => _unitIcons.putIfAbsent(kind, () {
      final Path p = parseStrokes(_iconStrokes[kind] ?? _iconStrokes[GlyphKind.basin]!);
      for (final (double x, double y, double r) in _iconCircles[kind] ?? const <(double, double, double)>[]) {
        p.addOval(Rect.fromCircle(center: Offset(x, y), radius: r));
      }
      return p;
    });

/// The icon placed at `c`, `s` units per unit.
Path iconAt(GlyphKind kind, Offset c, double s) => unitIcon(kind).transform(_placement(c, s));

Float64List _placement(Offset c, double s) => Float64List.fromList([s, 0, 0, 0, 0, s, 0, 0, 0, 0, 1, 0, c.dx, c.dy, 0, 1]);

/// A small path language: `M x,y`, `L x,y`, `C x1,y1 x2,y2 x,y`, `Z`, absolute, space-separated.
Path parseStrokes(String d) {
  final Path path = Path();
  String cmd = '';
  final List<Offset> buf = [];
  void flush() {
    if (cmd == 'M' && buf.isNotEmpty) {
      path.moveTo(buf.first.dx, buf.first.dy);
      for (final Offset o in buf.skip(1)) {
        path.lineTo(o.dx, o.dy);
      }
    } else if (cmd == 'L') {
      for (final Offset o in buf) {
        path.lineTo(o.dx, o.dy);
      }
    } else if (cmd == 'C') {
      for (int i = 0; i + 2 < buf.length; i += 3) {
        path.cubicTo(buf[i].dx, buf[i].dy, buf[i + 1].dx, buf[i + 1].dy, buf[i + 2].dx, buf[i + 2].dy);
      }
    }
    buf.clear();
  }

  for (String token in d.trim().split(RegExp(r'\s+'))) {
    if (token.isEmpty) continue;
    final String head = token[0];
    if ('MLCZ'.contains(head)) {
      flush();
      cmd = head;
      if (cmd == 'Z') {
        path.close();
        cmd = '';
        continue;
      }
      token = token.substring(1);
      if (token.isEmpty) continue;
    }
    final List<String> xy = token.split(',');
    if (xy.length == 2) buf.add(Offset(double.parse(xy[0]), double.parse(xy[1])));
  }
  flush();
  return path;
}

// ---- shapes: the status morph and the Expressive loading indicator ----

/// The glyph container: a circle that grows soft lobes (degraded), sharp spikes (failing), or
/// stretches into a pill (idle). `amp`, `sharp` and `pill` ride springs, so the shape morphs.
Path statusShape(Offset c, double r, {double amp = 0, double sharp = 2, double pill = 0, double rot = 0, int points = 96}) {
  final Path p = Path();
  for (int i = 0; i < points; i++) {
    final double th = i / points * math.pi * 2;
    final double w = 2 * math.pow(math.cos(6 * (th + rot)).abs(), math.max(0.3, sharp)).toDouble() - 1;
    final double rr = r * (1 + amp * w);
    final double ct = math.cos(th), st = math.sin(th);
    final double cx = ct * rr, cy = st * rr;
    final double ex = 1.42 * r * ct.sign * math.pow(ct.abs(), 0.5), ey = 0.72 * r * st.sign * math.pow(st.abs(), 0.5);
    final double x = c.dx + cx + (ex - cx) * pill, y = c.dy + cy + (ey - cy) * pill;
    if (i == 0) {
      p.moveTo(x, y);
    } else {
      p.lineTo(x, y);
    }
  }
  return p..close();
}

/// The M3 Expressive loading indicator's sequence: soft burst → cookie 9 → pentagon → pill →
/// sunny → cookie 4 → oval → circle (lobes, amplitude, sharpness).
const List<(int, double, double)> _loaderShapes = [(10, 0.1, 1.4), (9, 0.12, 1), (5, 0.12, 0.7), (2, 0.18, 1), (8, 0.1, 3), (4, 0.15, 1), (2, 0.08, 1), (1, 0, 1)];

double _lobe((int, double, double) s, double th) => 1 + s.$2 * (2 * math.pow(math.cos(s.$1 * th / 2).abs(), s.$3) - 1);

/// The loading indicator at time `t` (seconds): each shape morphs into the next and the whole
/// turns.
Path loaderShape(Offset c, double r, double t) {
  final double seg = t / 0.55;
  final int i = seg.floor() % _loaderShapes.length, j = (i + 1) % _loaderShapes.length;
  final double u = fract(seg), e = u * u * (3 - 2 * u), rot = t * 2.6;
  final Path p = Path();
  for (int k = 0; k < 72; k++) {
    final double th = k / 72 * math.pi * 2;
    final double rr = r * ((1 - e) * _lobe(_loaderShapes[i], th) + e * _lobe(_loaderShapes[j], th));
    final double x = c.dx + math.cos(th + rot) * rr, y = c.dy + math.sin(th + rot) * rr;
    if (k == 0) {
      p.moveTo(x, y);
    } else {
      p.lineTo(x, y);
    }
  }
  return p..close();
}
