import 'dart:math' as math;
import 'dart:ui';

/// The fractional part, for looping particles along a line.
double fract(double x) => x - x.floorToDouble();

/// The length of a polyline.
double polyLength(List<Offset> p) {
  double l = 0;
  for (int i = 1; i < p.length; i++) {
    l += (p[i] - p[i - 1]).distance;
  }
  return l;
}

/// The point a fraction `f` (0..1) of the way along a polyline.
Offset pointAlong(List<Offset> p, double f) {
  if (p.isEmpty) return Offset.zero;
  if (p.length == 1) return p.first;
  double g = f.clamp(0.0, 1.0) * polyLength(p);
  for (int i = 1; i < p.length; i++) {
    final double s = (p[i] - p[i - 1]).distance;
    if (g <= s || i == p.length - 1) {
      final double u = s == 0 ? 0 : math.min(1, g / s);
      return Offset.lerp(p[i - 1], p[i], u)!;
    }
    g -= s;
  }
  return p.last;
}

/// The piece of a polyline between fractions `f0` and `f1`, as `steps + 1` points.
List<Offset> slicePolyline(List<Offset> p, double f0, double f1, {int steps = 6}) => [for (int i = 0; i <= steps; i++) pointAlong(p, f0 + (f1 - f0) * i / steps)];

/// A Catmull–Rom curve through the waypoints, sampled `perSegment` points per span: the map's
/// curved connectors.
List<Offset> smoothThrough(List<Offset> w, {int perSegment = 12}) {
  if (w.length < 3) return List.of(w);
  final List<Offset> out = [];
  for (int i = 0; i < w.length - 1; i++) {
    final Offset p0 = w[math.max(0, i - 1)], p1 = w[i], p2 = w[i + 1], p3 = w[math.min(w.length - 1, i + 2)];
    for (int k = 0; k < perSegment; k++) {
      final double s = k / perSegment, s2 = s * s, s3 = s2 * s;
      out.add(Offset(
        0.5 * (2 * p1.dx + (-p0.dx + p2.dx) * s + (2 * p0.dx - 5 * p1.dx + 4 * p2.dx - p3.dx) * s2 + (-p0.dx + 3 * p1.dx - 3 * p2.dx + p3.dx) * s3),
        0.5 * (2 * p1.dy + (-p0.dy + p2.dy) * s + (2 * p0.dy - 5 * p1.dy + 4 * p2.dy - p3.dy) * s2 + (-p0.dy + 3 * p1.dy - 3 * p2.dy + p3.dy) * s3),
      ));
    }
  }
  out.add(w.last);
  return out;
}

/// A connector from `a` to `b` leaving and arriving horizontally (a cubic with horizontal
/// tangents), sampled: the Lucidchart-style curve between two glyphs.
List<Offset> hCurve(Offset a, Offset b, {int steps = 24}) {
  final double dx = (b.dx - a.dx).abs() * 0.5 + 12;
  final double sx = b.dx >= a.dx ? 1 : -1;
  final Offset c1 = Offset(a.dx + dx * sx, a.dy), c2 = Offset(b.dx - dx * sx, b.dy);
  return [
    for (int i = 0; i <= steps; i++)
      () {
        final double t = i / steps, u = 1 - t;
        return a * (u * u * u) + c1 * (3 * u * u * t) + c2 * (3 * u * t * t) + b * (t * t * t);
      }(),
  ];
}

/// A connector leaving and arriving vertically.
List<Offset> vCurve(Offset a, Offset b, {int steps = 24}) {
  final double dy = (b.dy - a.dy).abs() * 0.5 + 12;
  final double sy = b.dy >= a.dy ? 1 : -1;
  final Offset c1 = Offset(a.dx, a.dy + dy * sy), c2 = Offset(b.dx, b.dy - dy * sy);
  return [
    for (int i = 0; i <= steps; i++)
      () {
        final double t = i / steps, u = 1 - t;
        return a * (u * u * u) + c1 * (3 * u * u * t) + c2 * (3 * u * t * t) + b * (t * t * t);
      }(),
  ];
}

/// A polyline as a path.
Path polylinePath(List<Offset> p) {
  final Path path = Path();
  if (p.isEmpty) return path;
  path.moveTo(p.first.dx, p.first.dy);
  for (int i = 1; i < p.length; i++) {
    path.lineTo(p[i].dx, p[i].dy);
  }
  return path;
}

/// An orthogonal polyline with its corners rounded by `radius`.
Path roundedPolyline(List<Offset> p, double radius) {
  final Path path = Path();
  if (p.isEmpty) return path;
  path.moveTo(p.first.dx, p.first.dy);
  for (int i = 1; i < p.length - 1; i++) {
    final Offset a = p[i - 1], b = p[i], c = p[i + 1];
    final double l1 = (b - a).distance, l2 = (c - b).distance;
    if (l1 == 0 || l2 == 0) continue;
    final double q = math.min(radius, math.min(l1 / 2, l2 / 2));
    final Offset p1 = b + (a - b) * (q / l1), p2 = b + (c - b) * (q / l2);
    path.lineTo(p1.dx, p1.dy);
    path.quadraticBezierTo(b.dx, b.dy, p2.dx, p2.dy);
  }
  path.lineTo(p.last.dx, p.last.dy);
  return path;
}

/// A dashed copy of a path: dash and gap lengths in logical pixels.
Path dashPath(Path source, double dash, double gap) {
  final Path out = Path();
  for (final PathMetric m in source.computeMetrics()) {
    double d = 0;
    while (d < m.length) {
      final double end = math.min(m.length, d + dash);
      out.addPath(m.extractPath(d, end), Offset.zero);
      d = end + gap;
    }
  }
  return out;
}

/// Where a ray from `centre` toward `toward` leaves a circle of radius `r`.
Offset onCircle(Offset centre, Offset toward, double r) {
  final Offset d = toward - centre;
  final double l = d.distance;
  if (l == 0) return centre;
  return centre + d * (r / l);
}

/// An orthogonal route through `corners`, its corners rounded by `radius`, sampled densely
/// enough for particles to follow the drawn line.
List<Offset> orthoRoute(List<Offset> corners, {double radius = 8, int perCorner = 6}) {
  if (corners.length < 3) return List.of(corners);
  final List<Offset> out = [corners.first];
  for (int i = 1; i < corners.length - 1; i++) {
    final Offset a = corners[i - 1], b = corners[i], c = corners[i + 1];
    final double l1 = (b - a).distance, l2 = (c - b).distance;
    if (l1 == 0 || l2 == 0) continue;
    final double q = math.min(radius, math.min(l1 / 2, l2 / 2));
    final Offset p1 = b + (a - b) * (q / l1), p2 = b + (c - b) * (q / l2);
    out.add(p1);
    for (int k = 1; k < perCorner; k++) {
      final double t = k / perCorner, u = 1 - t;
      out.add(p1 * (u * u) + b * (2 * u * t) + p2 * (t * t));
    }
    out.add(p2);
  }
  out.add(corners.last);
  return out;
}
