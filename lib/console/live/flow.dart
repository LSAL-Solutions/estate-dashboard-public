import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'geometry.dart';
import 'palette.dart';
import 'scene.dart';

/// Draws traffic: each kind's base line once (static), its particles every frame.
class FlowArt {
  FlowArt._();

  /// Each flow's base line, built once and kept while the flow lives.
  static final Expando<Path> _bases = Expando<Path>('flowBase');

  static Path _base(SceneFlow f) => _bases[f] ??= switch (f.kind) {
        FlowKind.message => dashPath(polylinePath(f.points), 4, 3),
        FlowKind.lookup => dashPath(polylinePath(f.points), 1, 3.5),
        _ => polylinePath(f.points),
      };

  /// The base line, by kind.
  static void paintBase(Canvas canvas, SceneFlow f) {
    final Path p = _base(f);
    switch (f.kind) {
      case FlowKind.request || FlowKind.storage:
        canvas.drawPath(p, _stroke(LivePalette.ink.withValues(alpha: 0.42), 1.2));
      case FlowKind.inference:
        canvas.drawPath(p, _stroke(LivePalette.ink.withValues(alpha: 0.13), 3.4));
      case FlowKind.message:
        canvas.drawPath(p, _stroke(LivePalette.ink.withValues(alpha: 0.5), 1.2, cap: StrokeCap.butt));
      case FlowKind.lookup:
        canvas.drawPath(p, _stroke(LivePalette.ink.withValues(alpha: 0.55), 1.2));
      case FlowKind.replication:
        canvas.drawPath(p.shift(const Offset(0, -2.2)), _stroke(LivePalette.ink.withValues(alpha: 0.55), 0.9));
        canvas.drawPath(p.shift(const Offset(0, 2.2)), _stroke(LivePalette.ink.withValues(alpha: 0.55), 0.9));
      case FlowKind.deploy:
        canvas.drawPath(p, _stroke(LivePalette.sea.withValues(alpha: 0.22), 12));
    }
  }

  /// Dots a second for a measured rate on the key's swatches: one per request below one a
  /// second, then on a log scale, never more than twelve. (The live map counts instead: see
  /// [unitFor].)
  static double emission(double rate) => rate <= 1 ? rate : math.min(12, 1 + math.log(rate) / math.ln2);

  /// Each particle on the line at `t`: emitted [e] a second (shifted per line by its phase) and
  /// crossing at [speed] board units a second; [draw] gets its progress along the line, 0..1.
  static void _each(SceneFlow f, double t, double e, double speed, void Function(double p) draw) {
    final double travel = f.length / speed, period = 1 / e, offset = f.phase * period;
    final int last = ((t - offset) / period).floor();
    final int first = ((t - offset - travel) / period).ceil();
    for (int k = first; k <= last; k++) {
      final double p = (t - (k * period + offset)) / travel;
      if (p >= 0 && p <= 1) draw(p);
    }
  }

  /// How fast each kind's dots cross, board units a second.
  static double speedOf(FlowKind kind) => switch (kind) {
        FlowKind.inference => 220,
        FlowKind.message => 100,
        FlowKind.storage => 70,
        _ => 140,
      };

  /// The most dots a second the live map sends down its busiest line of a kind.
  static const double maxDots = 2;

  /// How many of a kind one dot stands for: 1 while the busiest line carries at most [maxDots]
  /// a second, else the smallest round number (2, 5, 10, 20, 50, …) that brings it there. The
  /// dots are then the measured traffic counted, not a picture of it.
  static double unitFor(double busiest) {
    double unit = 1;
    for (int i = 0; busiest / unit > maxDots && i < 30; i++) {
      unit *= i % 3 == 1 ? 2.5 : 2;
    }
    return unit;
  }

  /// [unitFor] each kind with a measured line among [lines] (deploys and lookups carry none).
  static Map<FlowKind, double> unitsOf(Iterable<SceneFlow> lines) {
    final Map<FlowKind, double> busiest = {};
    for (final f in lines) {
      final double? rate = f.rate;
      if (rate == null || rate <= 0 || f.kind == FlowKind.deploy) continue;
      busiest[f.kind] = math.max(busiest[f.kind] ?? 0, rate);
    }
    return {for (final MapEntry(key: k, value: v) in busiest.entries) k: unitFor(v)};
  }

  /// The particles at time `t` seconds, at the line's measured rate: requests run to the
  /// callee, inference pulses, messages ride hollow, storage slows and settles. A line with
  /// nothing measured on it, or nothing on it now, is drawn still. (The key's swatches; the live
  /// map sends its dots through [FlowEmitters].)
  static void paintParticles(Canvas canvas, SceneFlow f, double t, {double scale = 1}) {
    final List<Offset> a = f.points;
    final double l = f.length;
    if (l <= 0) return;
    if (f.kind == FlowKind.deploy) {
      paintRibbon(canvas, f, t);
      return;
    }
    final double? rate = f.rate;
    if (rate == null || rate <= 0) return;
    if (a.length < 2) return;
    _each(f, t, emission(rate), speedOf(f.kind), (p) => paintDot(canvas, f, p, scale: scale));
  }

  /// A deploy's ribbon: the change itself, not traffic.
  static void paintRibbon(Canvas canvas, SceneFlow f, double t) {
    final double head = fract(t * 0.35 + f.phase);
    canvas.drawPath(polylinePath(slicePolyline(f.points, math.max(0, head - 0.12), head)), _stroke(LivePalette.sea.withValues(alpha: 0.55), 12));
  }

  static final Paint _requestDot = Paint()..color = LivePalette.ink.withValues(alpha: 0.85);
  static final Paint _pulse = _stroke(LivePalette.ink.withValues(alpha: 0.9), 3.4);
  static final Paint _messageFill = Paint()..color = LivePalette.white;
  static final Paint _messageRing = _stroke(LivePalette.ink, 1.1);

  /// One dot on [f], [p] of the way along (0..1), drawn its kind's way.
  static void paintDot(Canvas canvas, SceneFlow f, double p, {double scale = 1}) {
    final List<Offset> a = f.points;
    switch (f.kind) {
      case FlowKind.request:
        canvas.drawCircle(pointAlong(a, p), 1.7 * scale, _requestDot);
      case FlowKind.inference:
        canvas.drawPath(polylinePath(slicePolyline(a, math.max(0, p - 18 / f.length), p)), _pulse);
      case FlowKind.message:
        final Offset q = pointAlong(a, p);
        canvas.drawCircle(q, 1.7 * scale, _messageFill);
        canvas.drawCircle(q, 1.7 * scale, _messageRing);
      case FlowKind.storage:
        final double s = 1 - math.pow(1 - p, 2.2).toDouble();
        canvas.drawCircle(pointAlong(a, s), 2.1 * scale, Paint()..color = LivePalette.ink.withValues(alpha: 0.9 * (1 - math.pow(p, 6).toDouble())));
      default:
    }
  }

  static Paint _stroke(Color c, double w, {StrokeCap cap = StrokeCap.round}) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = cap
    ..strokeJoin = StrokeJoin.round;
}

/// The live map's dots, line by line, as they were sent: one leaves when the line's measured rate
/// says one is due and crosses at its kind's pace from then on. A new reading of the estate (every
/// ten seconds) changes how often the next ones leave, never where those already on the line
/// are, so the traffic never jumps, races ahead or starts over when the rates move. A line first
/// seen, or seen again after a pause, starts full, as if it had been running all along.
class FlowEmitters {
  final Map<String, _Emitter> _lines = {};
  double _swept = 0;

  /// A pause longer than this (the tab hidden, the line filtered off) starts the line afresh.
  static const double resync = 1;

  /// Paints [f]'s dots at [t] seconds, [perSecond] of them leaving its source a second.
  void paint(Canvas canvas, SceneFlow f, double t, double perSecond) {
    final double travel = f.length / FlowArt.speedOf(f.kind);
    if (travel <= 0 || f.points.length < 2) return;
    final double e = perSecond.clamp(0.0, 50.0);
    final String key = '${f.kind.name}|${f.from}>${f.to}';
    final _Emitter? had = _lines[key];
    final _Emitter line = had == null || t < had.at || t - had.at > resync ? (_lines[key] = _Emitter.steady(t, e, travel, f.phase)) : had;
    line.advance(t, e);
    line.births.removeWhere((b) => t - b > travel);
    for (final b in line.births) {
      FlowArt.paintDot(canvas, f, (t - b) / travel);
    }
    // forget the lines no longer drawn
    if (t - _swept > 5 || t < _swept) {
      _lines.removeWhere((_, l) => (t - l.at).abs() > 5);
      _swept = t;
    }
  }

  /// The dots on [f] now, as fractions of the way along (oldest, furthest first); for tests.
  List<double> positions(SceneFlow f, double t) {
    final _Emitter? line = _lines['${f.kind.name}|${f.from}>${f.to}'];
    final double travel = f.length / FlowArt.speedOf(f.kind);
    return [for (final b in line?.births ?? const <double>[]) (t - b) / travel];
  }
}

/// One line's dots: when each left, and how much of the next is due.
class _Emitter {
  /// The line as if it had been running at [perSecond] all along: dots spaced evenly back from
  /// now, the newest [phase] of a gap ago, so lines do not move in step.
  _Emitter.steady(this.at, double perSecond, double travel, double phase) : due = perSecond > 0 ? phase : 0 {
    if (perSecond <= 0) return;
    for (double age = phase / perSecond; age < travel; age += 1 / perSecond) {
      births.insert(0, at - age);
    }
  }

  double at;
  double due;
  final List<double> births = [];

  void advance(double t, double perSecond) {
    if (perSecond > 0) {
      due += perSecond * (t - at);
      for (int i = 0; due >= 1 && i < 100; i++) {
        due -= 1;
        // when it fell due within the frame, so dots keep their spacing at any frame rate
        births.add(t - due / perSecond);
      }
    }
    at = t;
  }
}

/// A traffic kind's line, drawn small: the Layers menu's traffic items and the cluster pane's rows.
class FlowSwatch extends CustomPainter {
  const FlowSwatch(this.kind);
  final FlowKind kind;

  @override
  void paint(Canvas canvas, Size size) {
    final double y = size.height / 2;
    final Paint line = Paint()
      ..color = LivePalette.ink
      ..strokeWidth = 1.3
      ..strokeCap = StrokeCap.round;
    switch (kind) {
      case FlowKind.request:
        canvas.drawLine(Offset(1, y), Offset(size.width - 1, y), line);
        canvas.drawCircle(Offset(9, y), 2, Paint()..color = LivePalette.ink);
        canvas.drawCircle(Offset(18, y), 2, Paint()..color = LivePalette.ink);
      case FlowKind.inference:
        canvas.drawLine(Offset(2, y), Offset(size.width - 2, y), Paint()
          ..color = LivePalette.ink.withValues(alpha: 0.18)
          ..strokeWidth = 3.4
          ..strokeCap = StrokeCap.round);
        canvas.drawLine(Offset(10, y), Offset(18, y), Paint()
          ..color = LivePalette.ink
          ..strokeWidth = 3.4
          ..strokeCap = StrokeCap.round);
      case FlowKind.message:
        for (double x = 1; x < size.width; x += 7) {
          canvas.drawLine(Offset(x, y), Offset(x + 4, y), line..strokeCap = StrokeCap.butt);
        }
        canvas.drawCircle(Offset(13, y), 2.2, Paint()..color = LivePalette.white);
        canvas.drawCircle(Offset(13, y), 2.2, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = LivePalette.ink);
      case FlowKind.storage:
        canvas.drawLine(Offset(1, y), Offset(size.width - 4, y), line);
        canvas.drawCircle(Offset(8, y), 2.4, Paint()..color = LivePalette.ink);
        canvas.drawCircle(Offset(16, y), 2.4, Paint()..color = LivePalette.ink.withValues(alpha: 0.45));
        canvas.drawLine(Offset(size.width - 1.5, 1.5), Offset(size.width - 1.5, size.height - 1.5), line..strokeWidth = 1.6);
      case FlowKind.lookup:
        for (double x = 1; x < size.width; x += 4.5) {
          canvas.drawCircle(Offset(x, y), 0.7, Paint()..color = LivePalette.ink);
        }
        canvas.drawCircle(Offset(13, y), 2, Paint()..color = LivePalette.ink);
      case FlowKind.replication || FlowKind.deploy:
        canvas.drawLine(Offset(1, y - 2), Offset(size.width - 1, y - 2), line);
        canvas.drawLine(Offset(1, y + 2), Offset(size.width - 1, y + 2), line);
    }
  }

  @override
  bool shouldRepaint(FlowSwatch old) => old.kind != kind;
}
