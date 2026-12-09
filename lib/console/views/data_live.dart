import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/estate_theme.dart';
import '../console_state.dart';
import '../frame/live_frame.dart';
import '../live/geometry.dart';
import '../live/palette.dart';
import '../live/zoomable_board.dart';
import '../model/estate_data.dart';

/// The Data destination: the lake drawn in section. Gold sits on top in two lenses (lab, prod),
/// silver under it, bronze at the bottom, each bucket in prefix layers as thick as their bytes; a
/// layer written in the last three hours glows along its top. Pollers are springs that bubble into
/// the layers they feed; every key that deposits, and every sealer that draws, is a well down to
/// the layers it may touch. Garage's nodes are the bedrock, replicated. Beside it: the layer
/// picked, the buckets, the springs and the read-only keys.
class DataLive extends StatefulWidget {
  const DataLive({super.key, required this.supportingWidth});
  final double supportingWidth;

  @override
  State<DataLive> createState() => _DataLiveState();
}

class _DataLiveState extends State<DataLive> {
  bool _table = false;

  /// The layer picked: `bucket/prefix`, or `bucket/` for a bucket drawn whole.
  String? _picked;

  void _pick(String? id) => setState(() => _picked = _picked == id ? null : id);

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final LakeWorkspace? lake = EstateData.lake;
    return TwoPanes(
      primary: Padding(
        padding: const EdgeInsets.fromLTRB(24, 18, 24, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              spacing: 12,
              children: [
                Flexible(child: Text('The lake in section', maxLines: 1, overflow: TextOverflow.ellipsis, style: GoogleFonts.archivo(fontSize: 16, fontWeight: FontWeight.w600, color: LivePalette.ink))),
                if (lake?.health != null)
                  Container(
                    height: 24,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: lake!.health!.healthy ? LivePalette.quiet : LivePalette.emberContainer, borderRadius: BorderRadius.circular(EstateShape.tag)),
                    child: Text([lake.health!.statusWord, ?lake.health!.nodesWords].join(' · ').toUpperCase(), style: GoogleFonts.ibmPlexMono(fontSize: 11, color: lake.health!.healthy ? LivePalette.ink : LivePalette.emberDeep)),
                  ),
                const Spacer(),
                SegmentedButton<bool>(
                  showSelectedIcon: true,
                  segments: const [ButtonSegment(value: false, label: Text('Strata')), ButtonSegment(value: true, label: Text('Prefixes'))],
                  selected: {_table},
                  onSelectionChanged: (s) => setState(() => _table = s.first),
                ),
                if (!state.paneOpen)
                  const PaneButton(),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: lake == null || lake.failed
                  ? Center(child: Text(lake == null ? 'The lake was not read: the ops service sent no lake block.' : 'The lake was not read · ${lake.error}', style: GoogleFonts.archivo(fontSize: 14, color: LivePalette.muted)))
                  : _table
                      ? _PrefixTable(lake: lake, picked: _picked, onPick: _pick)
                      : _Section(lake: lake, picked: _picked, onPick: _pick),
            ),
          ],
        ),
      ),
      supporting: _LakePane(lake: lake, picked: _picked, onUnpick: () => _pick(_picked)),
      supportingWidth: widget.supportingWidth,
      open: state.paneOpen,
    );
  }
}

/// One drawn layer: a bucket's prefix, or the bucket itself when it lists none.
class _Layer {
  _Layer(this.bucket, this.prefix, this.rect);
  final LakeBucket bucket;
  final LakePrefix? prefix;
  final Rect rect;

  String get id => '${bucket.name}/${prefix?.prefix ?? ''}';
  num? get lastWrite => prefix?.lastModified ?? bucket.lastWrite;
  num? get bytes => prefix?.bytes ?? bucket.bytes;
  bool get empty => prefix == null && bucket.empty;
  String get label => prefix?.prefix ?? bucket.name;
  String get sub => prefix?.sizeWords ?? bucket.sizeWords;
}

/// A key drawn as a well: its shaft and the taps where it deposits (▼) or draws (▲).
class _Well {
  _Well(this.key, this.x, this.taps);
  final String key;
  final double x;

  /// Each tap: where (the bucket's middle), whether the key may write there, and whether that
  /// bucket was written in the last two minutes (only then do its deposits move).
  final List<(double, bool, bool)> taps;
  double get bottom => taps.fold(0.0, (a, t) => math.max(a, t.$1)) + 12;
}

/// The section's geometry on a board 1000 wide, shared by the painter and the hit test. The
/// board's height follows the pane (600 to 820), and the layers thicken to fill it.
class _Strata {
  _Strata._(this.height, this.surface, this.layers, this.tiers, this.wells, this.springs, this.bedrock, this.readers, this.shift);

  static const double width = 1000, x0 = 190, x1 = 880, xm = (x0 + x1) / 2;

  /// The board's height for a pane of this size.
  static double heightFor(Size size) => (width * size.height / math.max(1, size.width)).clamp(600.0, 820.0);

  final double height;
  final double surface;

  /// How far the drawing moves down so it sits in the middle of the board's height.
  final double shift;

  final List<_Layer> layers;

  /// GOLD / SILVER / BRONZE and where each tier begins.
  final List<(String, double, double)> tiers;
  final List<_Well> wells;
  final List<(LakePoller, Offset, double)> springs;
  final Rect bedrock;

  /// Read-only keys with no well: (key, the buckets it reads).
  final List<(String, List<String>)> readers;

  static int _tier(String name) => name.startsWith('gold') ? 0 : name.startsWith('silver') ? 1 : 2;

  /// A layer's thickness: the log of its bytes, so a 1 kB index and 170 MB of odds both read.
  static double _thickness(num? bytes) => bytes == null || bytes <= 0 ? 22 : 12 + 14 * math.log(1 + bytes / 1e5) / math.ln10;

  static _Strata of(LakeWorkspace lake, {double height = 600}) {
    final double grow = (1 + (height - 600) * 0.9 / 230).clamp(1.0, 2.2);
    final double surface = 98 + (height - 600) * 0.15;
    final List<_Layer> layers = [];
    final List<(String, double, double)> tiers = [];
    final Map<String, (double, double)> bucketBand = {};
    double y = surface + 12;
    for (final (t, word) in const [(0, 'GOLD'), (1, 'SILVER'), (2, 'BRONZE')]) {
      // an empty bucket is left out until its first write lands (the pane still lists it)
      final List<LakeBucket> here = [for (final b in lake.buckets) if (_tier(b.name) == t && !b.empty) b]..sort((a, b) => a.name.compareTo(b.name));
      if (here.isEmpty) continue;
      // lab on the left, prod on the right; a bucket of neither spans the width
      double bottom = y;
      for (final b in here) {
        final bool lab = b.name.endsWith('-lab'), prod = b.name.endsWith('-prod');
        final double left = prod ? xm + 6 : x0, right = lab ? xm - 6 : x1;
        double top = y;
        final List<LakePrefix> prefixes = [...b.prefixes]..sort((p, q) => p.prefix.compareTo(q.prefix));
        if (prefixes.isEmpty) {
          final double h = _thickness(b.bytes) * grow;
          layers.add(_Layer(b, null, Rect.fromLTRB(left, top, right, top + h)));
          top += h + 2;
        } else {
          for (final p in prefixes) {
            final double h = _thickness(p.bytes) * grow;
            layers.add(_Layer(b, p, Rect.fromLTRB(left, top, right, top + h)));
            top += h + 2;
          }
        }
        bucketBand[b.name] = (y, top - 2);
        bottom = math.max(bottom, top - 2);
      }
      tiers.add((word, y, bottom));
      y = bottom + 10 * grow;
    }

    // springs: each poller feeds the layers named like it (odds-poller → odds/…), else bronze
    final List<(LakePoller, Offset, double)> springs = [];
    for (final (i, p) in lake.pollers.indexed) {
      final String stem = p.name.split('-').first;
      final List<_Layer> fed = [for (final l in layers) if (_tier(l.bucket.name) == 2 && l.label.startsWith(stem)) l];
      final double into = fed.isEmpty ? (tiers.isEmpty ? y : (tiers.last.$2 + tiers.last.$3) / 2) : fed.map((l) => l.rect.center.dy).reduce(math.max);
      springs.add((p, Offset(80, into - 6 - i * 92), into));
    }

    // wells: keys that deposit somewhere, and the sealers; a poller's key is the springs, the
    // rest read only and are listed beside the section
    final Map<String, List<(String, LakeGrant)>> byKey = {};
    for (final b in lake.buckets) {
      for (final g in b.grants) {
        byKey.putIfAbsent(g.key, () => []).add((b.name, g));
      }
    }
    final List<_Well> wells = [];
    final List<(String, List<String>)> readers = [];
    final Map<int, int> perLens = {};
    final List<String> keys = byKey.keys.toList()..sort();
    for (final k in keys) {
      final List<(String, LakeGrant)> grants = byKey[k]!;
      final bool writes = grants.any((e) => e.$2.write);
      if (k.endsWith('-poller') && lake.pollers.isNotEmpty) continue;
      if (!writes && !k.endsWith('-sealer')) {
        readers.add((k, [for (final e in grants) e.$1]));
        continue;
      }
      final int lens = k.contains('prod') ? 2 : k.contains('lab') ? 0 : 1;
      final int n = perLens[lens] = (perLens[lens] ?? 0) + 1;
      // from the lens's right edge leftward, clear of the layers' labels on the left
      final double x = switch (lens) { 0 => xm - 36 - (n - 1) * 78, 2 => x1 - 30 - (n - 1) * 78, _ => xm + 30 + (n - 1) * 78 };
      wells.add(_Well(k, x, [
        for (final (bucket, g) in grants)
          if (bucketBand[bucket] case (final double top, final double bottom)) ((top + bottom) / 2, g.write, _fresh(lake, lake.buckets.firstWhere((b) => b.name == bucket).lastWrite)),
      ]));
    }

    final double rockTop = y + 18;
    // the key sits 50 under the bedrock: centre what is drawn in what is left
    final double shift = math.max(0, (height - (rockTop + 62 + 66)) / 2);
    return _Strata._(height, surface, layers, tiers, wells, springs, Rect.fromLTRB(x0, rockTop, x1, rockTop + 62), readers, shift);
  }

  /// The layer under a board point, if any.
  _Layer? layerAt(Offset p) {
    for (final l in layers) {
      if (l.rect.inflate(1).contains(p - Offset(0, shift))) return l;
    }
    return null;
  }
}

/// Written in the last two minutes, by the lake's clock: what moves on the section moves only
/// then.
bool _fresh(LakeWorkspace lake, num? at) => at != null && lake.now - at < 120;

/// The board → pane transform: the section scaled to fit, centred.
(double, Offset) _fit(Size size, double height) {
  final double s = math.min(size.width / _Strata.width, size.height / height);
  return (s, Offset((size.width - _Strata.width * s) / 2, (size.height - height * s) / 2));
}

class _Section extends StatefulWidget {
  const _Section({required this.lake, required this.picked, required this.onPick});
  final LakeWorkspace lake;
  final String? picked;
  final ValueChanged<String?> onPick;

  @override
  State<_Section> createState() => _SectionState();
}

class _SectionState extends State<_Section> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker((e) => _t.value = e.inMicroseconds / 1e6);
  final ValueNotifier<double> _t = ValueNotifier(0);
  final Map<String, TextPainter> _labels = {};
  String? _hover;
  bool _reduce = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduce = MediaQuery.disableAnimationsOf(context);
    if (_reduce) {
      _ticker.stop();
    } else if (!_ticker.isActive) {
      _ticker.start();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _t.dispose();
    for (final tp in _labels.values) {
      tp.dispose();
    }
    super.dispose();
  }

  _Layer? _hit(_Strata strata, Size size, Offset local) {
    final (double s, Offset o) = _fit(size, strata.height);
    return strata.layerAt((local - o) / s);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      // the section is a board in the Estate map's viewport: pointers arrive in board units
      final _Strata strata = _Strata.of(widget.lake, height: _Strata.heightFor(ZoomableBoard.room(context, c)));
      final Size board = Size(_Strata.width, strata.height);
      return ZoomableBoard(
        board: board,
        child: MouseRegion(
          cursor: _hover == null ? MouseCursor.defer : SystemMouseCursors.click,
          onHover: (e) {
            final String? id = _hit(strata, board, e.localPosition)?.id;
            if (id != _hover) setState(() => _hover = id);
          },
          onExit: (_) => setState(() => _hover = null),
          child: GestureDetector(
            onTapUp: (e) => widget.onPick(_hit(strata, board, e.localPosition)?.id),
            child: ValueListenableBuilder<double>(
              valueListenable: _t,
              builder: (context, t, _) => CustomPaint(
                size: board,
                painter: _SectionPainter(lake: widget.lake, strata: strata, t: _reduce ? 3.2 : t, picked: widget.picked, hover: _hover, labels: _labels),
              ),
            ),
          ),
        ),
      );
    });
  }
}

class _SectionPainter extends CustomPainter {
  _SectionPainter({required this.lake, required this.strata, required this.t, required this.picked, required this.hover, required this.labels});
  final LakeWorkspace lake;
  final _Strata strata;
  final double t;
  final String? picked;
  final String? hover;
  final Map<String, TextPainter> labels;

  static const double x0 = _Strata.x0, x1 = _Strata.x1;

  Paint _stroke(Color c, double w) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = c;

  /// Text, laid out once and kept: the section repaints every frame.
  void _text(Canvas canvas, Offset at, String text, {double size = 10, FontWeight weight = FontWeight.w400, Color color = LivePalette.ink, bool mono = true, TextAlign align = TextAlign.left, double spacing = 0}) {
    final String key = '$text|$size|${weight.value}|${color.toARGB32()}|$mono|$spacing';
    final TextPainter tp = labels[key] ??= TextPainter(
      text: TextSpan(text: text, style: mono ? GoogleFonts.ibmPlexMono(fontSize: size, fontWeight: weight, color: color, letterSpacing: spacing) : GoogleFonts.archivo(fontSize: size, fontWeight: weight, color: color, letterSpacing: spacing)),
      textDirection: TextDirection.ltr,
    )..layout();
    final double dx = switch (align) { TextAlign.center => -tp.width / 2, TextAlign.right => -tp.width, _ => 0 };
    tp.paint(canvas, at + Offset(dx, -tp.height / 2));
  }

  /// A layer's top edge, gently waved: strata are land, not boxes.
  List<Offset> _edge(double a, double b, double y, double ph) => [for (double x = a; x <= b + 0.1; x += 12) Offset(math.min(x, b), y + math.sin(x * 0.03 + ph) * 1.4)];

  Path _band(Rect r, double ph) {
    final List<Offset> top = _edge(r.left, r.right, r.top, ph), bottom = _edge(r.left, r.right, r.bottom, ph + 1).reversed.toList();
    return polylinePath([...top, ...bottom])..close();
  }

  static const Map<int, Color> _tierFill = {0: Color(0xFFF1E4C4), 1: Color(0xFFF6F5F1), 2: Color(0xFFE9DDCB)};

  @override
  void paint(Canvas canvas, Size size) {
    final (double s, Offset o) = _fit(size, strata.height);
    canvas.save();
    canvas.translate(o.dx, o.dy);
    canvas.scale(s);
    canvas.translate(0, strata.shift);
    _paint(canvas);
    canvas.restore();
  }

  void _paint(Canvas canvas) {
    final double surface = strata.surface;
    _text(canvas, const Offset(24, 30), 'LAYERS BY BUCKET AND PREFIX · THICKNESS BY BYTES · FRESH DEPOSITS GLOW', size: 9.5, spacing: 0.8, color: LivePalette.muted);
    // the surface, where data arrives
    canvas.drawLine(Offset(x0 - 20, surface), Offset(x1 + 20, surface), _stroke(LivePalette.ink.withValues(alpha: 0.6), 1.4));
    _text(canvas, Offset(x1 + 26, surface), 'surface', size: 9.5, color: LivePalette.muted);

    for (final (word, top, _) in strata.tiers) {
      _text(canvas, Offset(x0 - 14, top + 9), word, size: 9.5, weight: FontWeight.w500, spacing: 1, align: TextAlign.right, color: word == 'SILVER' ? LivePalette.muted : LivePalette.ink);
    }

    // the layers
    final Paint hatch = _stroke(LivePalette.ink.withValues(alpha: 0.28), 1);
    for (final (i, l) in strata.layers.indexed) {
      final int tier = _Strata._tier(l.bucket.name);
      final double ph = i * 0.7 + tier;
      final Path band = _band(l.rect, ph);
      final bool deep = (l.bytes ?? 0) > 5e7;
      canvas.drawPath(band, Paint()..color = l.empty ? _tierFill[1]! : (deep ? Color.lerp(_tierFill[tier]!, LivePalette.brass, 0.06)! : _tierFill[tier]!));
      if (l.empty) {
        canvas.save();
        canvas.clipPath(band);
        for (double x = l.rect.left - l.rect.height; x < l.rect.right; x += 6) {
          canvas.drawLine(Offset(x, l.rect.bottom), Offset(x + l.rect.height, l.rect.top), hatch);
        }
        canvas.restore();
      }
      canvas.drawPath(band, _stroke(LivePalette.hair, 1));
      if (l.id == hover && l.id != picked) canvas.drawPath(band, Paint()..color = LivePalette.ink.withValues(alpha: 0.06));
      // fresh: written in the last three hours, a brass seam along the top that breathes
      final num? at = l.lastWrite;
      if (at != null) {
        final double mins = (lake.now - at) / 60;
        if (mins < 180) {
          final double strength = math.max(0.15, 1 - mins / 180), p = 0.5 + 0.5 * math.sin(t * 2.2 + ph);
          canvas.drawPath(polylinePath(_edge(l.rect.left + 4, l.rect.right - 4, l.rect.top + 1.5, ph)), _stroke(LivePalette.brass.withValues(alpha: strength * (0.35 + 0.45 * p)), 2.6));
        }
      }
      final double h = l.rect.height;
      final String label = l.empty ? '${l.label} · empty' : l.label;
      if (h > 30 && !l.empty) {
        _text(canvas, Offset(l.rect.left + 14, l.rect.center.dy - 6), label, weight: FontWeight.w500);
        _text(canvas, Offset(l.rect.left + 14, l.rect.center.dy + 7), l.sub, size: 8.5, color: LivePalette.inkSoft);
      } else {
        _text(canvas, Offset(l.rect.left + 14, l.rect.center.dy), l.empty ? label : '$label · ${l.sub}', size: h < 16 ? 8.5 : 9, weight: FontWeight.w500, color: l.empty ? LivePalette.muted : LivePalette.ink);
      }
      if (l.id == picked) canvas.drawPath(band, _stroke(LivePalette.ink, 2));
    }

    // springs: pollers bubbling into what they feed
    for (final (p, c, into) in strata.springs) {
      final Color ink = p.failing ? LivePalette.ember : p.late ? LivePalette.brassDeep : LivePalette.ink;
      // a spring wells up only for the two minutes after its poller last succeeded
      final bool welling = !p.suspended && !p.failing && _fresh(lake, p.lastSuccessAt);
      if (welling) {
        for (int k = 0; k < 3; k++) {
          final double g = fract(t / 2.4 + k / 3);
          canvas.drawCircle(c, 5 + g * 22, _stroke(ink.withValues(alpha: 0.55 * (1 - g)), 1.3));
        }
      }
      final List<Offset> line = [c + const Offset(8, 0), Offset(x0 - 4, into)];
      canvas.drawPath(polylinePath(line), _stroke(ink.withValues(alpha: 0.45), 1.2));
      if (welling) {
        for (int i = 0; i < 2; i++) {
          final double u = fract(t / 2.2 + i / 2), f = 1 - math.pow(1 - u, 2.2).toDouble();
          canvas.drawCircle(pointAlong(line, f), 2.2, Paint()..color = ink.withValues(alpha: 0.9 * (1 - math.pow(u, 6).toDouble())));
        }
      }
      canvas.drawCircle(c, 6, Paint()..color = LivePalette.white);
      final Paint ring = _stroke(ink, 1.8);
      canvas.drawPath(p.suspended ? dashPath(Path()..addOval(Rect.fromCircle(center: c, radius: 6)), 2, 2) : (Path()..addOval(Rect.fromCircle(center: c, radius: 6))), ring);
      _text(canvas, c + const Offset(0, 40), p.name, size: 12, weight: FontWeight.w600, mono: false, align: TextAlign.center);
      _text(canvas, c + const Offset(0, 54), p.failing ? 'last run failed' : p.suspended ? 'suspended' : p.scheduleWords, size: 9, color: p.failing ? LivePalette.emberDeep : LivePalette.muted, align: TextAlign.center);
    }

    // wells: each key's shaft, ▼ where it deposits, ▲ where it draws
    for (final w in strata.wells) {
      final double top = surface - 22;
      canvas.drawRRect(RRect.fromLTRBR(w.x - 4, top, w.x + 4, w.bottom, const Radius.circular(EstateShape.tag)), Paint()..color = LivePalette.white);
      canvas.drawRRect(RRect.fromLTRBR(w.x - 4, top, w.x + 4, w.bottom, const Radius.circular(EstateShape.tag)), _stroke(LivePalette.ink, 1.3));
      _text(canvas, Offset(w.x, top - 12), w.key, size: 12, weight: FontWeight.w600, mono: false, align: TextAlign.center);
      for (final (y, write, fresh) in w.taps) {
        // a deposit moves down the shaft only after a real write; reads are not measured
        if (write && fresh) {
          final double u = fract(t / 1.8 + y / 97);
          final double yy = top + 4 + (y - top - 12) * u;
          canvas.drawCircle(Offset(w.x, yy), 1.8, Paint()..color = LivePalette.ink);
          canvas.drawCircle(Offset(w.x, yy), 1.8, _stroke(LivePalette.ink.withValues(alpha: 0.85), 1));
        }
        canvas.drawCircle(Offset(w.x, y), 7, Paint()..color = write ? LivePalette.ink : LivePalette.white);
        canvas.drawCircle(Offset(w.x, y), 7, _stroke(LivePalette.ink, 1.4));
        canvas.drawPath(
          polylinePath(write ? [Offset(w.x - 3, y - 1.5), Offset(w.x, y + 2.5), Offset(w.x + 3, y - 1.5)] : [Offset(w.x - 3, y + 1.5), Offset(w.x, y - 2.5), Offset(w.x + 3, y + 1.5)]),
          _stroke(write ? LivePalette.white : LivePalette.ink, 1.4),
        );
      }
    }

    // bedrock: Garage's nodes, side by side, the replication between them a double line
    final List<LakeNode> nodes = lake.nodes;
    final Rect rock = strata.bedrock;
    if (nodes.isNotEmpty) {
      final double gap = 20, w = (rock.width - gap * (nodes.length - 1)) / nodes.length;
      for (final (i, n) in nodes.indexed) {
        final Rect r = Rect.fromLTWH(rock.left + i * (w + gap), rock.top, w, rock.height);
        final Color node = LivePalette.node(EstateData.k8sNode(n.zone)?.color ?? i);
        canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(EstateShape.card)), Paint()..color = n.down ? LivePalette.emberContainer : Color.lerp(node, LivePalette.white, 0.88)!);
        canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(EstateShape.card)), _stroke(n.down ? LivePalette.ember : LivePalette.hair, 1));
        canvas.drawCircle(r.topLeft + const Offset(20, 20), 5, Paint()..color = node);
        canvas.drawCircle(r.topLeft + const Offset(20, 20), 5, _stroke(LivePalette.white, 1.5));
        _text(canvas, r.topLeft + const Offset(32, 20), n.label.isEmpty ? 'node ${i + 1}' : n.label, size: 12, weight: FontWeight.w600, mono: false);
        _text(canvas, r.topLeft + const Offset(32, 38), n.down ? 'DOWN${n.lastSeenWords == null ? '' : ' · ${n.lastSeenWords}'}' : n.dataWords, size: 9.5, color: n.down ? LivePalette.emberDeep : Color.lerp(node, LivePalette.ink, 0.45)!);
        final double? free = n.dataFree;
        if (free != null) {
          final Rect bar = Rect.fromLTWH(r.left + 32, r.bottom - 12, math.min(220, w - 52), 4);
          canvas.drawRRect(RRect.fromRectAndRadius(bar, const Radius.circular(EstateShape.bar)), Paint()..color = LivePalette.white);
          canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(bar.left, bar.top, bar.width * (1 - free), bar.height), const Radius.circular(EstateShape.bar)), Paint()..color = n.dataLow ? LivePalette.ember : node);
        }
        if (i > 0) {
          final double x = r.left - gap / 2;
          canvas.drawLine(Offset(x - 10, rock.center.dy - 4), Offset(x + 10, rock.center.dy - 4), _stroke(LivePalette.ink, 1.4));
          canvas.drawLine(Offset(x - 10, rock.center.dy + 4), Offset(x + 10, rock.center.dy + 4), _stroke(LivePalette.ink, 1.4));
        }
      }
      if (lake.health != null) _text(canvas, Offset(rock.center.dx, rock.bottom + 18), lake.health!.line.toUpperCase(), size: 9.5, spacing: 0.6, color: LivePalette.muted, align: TextAlign.center);
    }

    // the key, bottom right
    final double ky = rock.bottom + 50;
    canvas.drawCircle(Offset(x1 - 120, ky), 7, Paint()..color = LivePalette.ink);
    canvas.drawPath(polylinePath([Offset(x1 - 123, ky - 1.5), Offset(x1 - 120, ky + 2.5), Offset(x1 - 117, ky - 1.5)]), _stroke(LivePalette.white, 1.4));
    _text(canvas, Offset(x1 - 106, ky), 'deposits');
    canvas.drawCircle(Offset(x1 - 40, ky), 7, Paint()..color = LivePalette.white);
    canvas.drawCircle(Offset(x1 - 40, ky), 7, _stroke(LivePalette.ink, 1.4));
    canvas.drawPath(polylinePath([Offset(x1 - 43, ky + 1.5), Offset(x1 - 40, ky - 2.5), Offset(x1 - 37, ky + 1.5)]), _stroke(LivePalette.ink, 1.4));
    _text(canvas, Offset(x1 - 26, ky), 'draws');
    canvas.drawLine(Offset(x1 - 230, ky), Offset(x1 - 196, ky), _stroke(LivePalette.brass.withValues(alpha: 0.8), 2.6));
    _text(canvas, Offset(x1 - 190, ky), 'fresh');
  }

  @override
  bool shouldRepaint(_SectionPainter old) => true;
}

/// The prefixes as a table, the newest write first; empty buckets after them.
class _PrefixTable extends StatelessWidget {
  const _PrefixTable({required this.lake, required this.picked, required this.onPick});
  final LakeWorkspace lake;
  final String? picked;
  final ValueChanged<String?> onPick;

  @override
  Widget build(BuildContext context) {
    final List<(LakeBucket, LakePrefix?)> rows = [
      for (final (b, p) in lake.prefixesByWrite) (b, p),
      for (final b in lake.buckets)
        if (b.prefixes.isEmpty) (b, null),
    ];
    final TextStyle mono = GoogleFonts.ibmPlexMono(fontSize: 12.5, color: LivePalette.ink);
    return SingleChildScrollView(
      child: Material(
        type: MaterialType.transparency,
        child: DataTable(
          showCheckboxColumn: false,
          headingTextStyle: GoogleFonts.archivo(fontSize: 13, fontWeight: FontWeight.w600, color: LivePalette.inkSoft),
          dataTextStyle: GoogleFonts.archivo(fontSize: 13.5, color: LivePalette.ink),
          columns: const [DataColumn(label: Text('Bucket')), DataColumn(label: Text('Prefix')), DataColumn(label: Text('Objects'), numeric: true), DataColumn(label: Text('Size'), numeric: true), DataColumn(label: Text('Last write'))],
          rows: [
            for (final (b, p) in rows)
              DataRow(
                selected: picked == '${b.name}/${p?.prefix ?? ''}',
                onSelectChanged: (_) => onPick('${b.name}/${p?.prefix ?? ''}'),
                cells: [
                  DataCell(Text(b.name, style: const TextStyle(fontWeight: FontWeight.w600))),
                  DataCell(Text(p?.prefix ?? (b.empty ? 'empty' : '—'), style: p == null ? GoogleFonts.archivo(fontSize: 13.5, color: LivePalette.muted) : null)),
                  DataCell(Text(p?.objectsCount ?? countWords(b.objects), style: mono)),
                  DataCell(Text(bytesWords(p?.bytes ?? b.bytes), style: mono)),
                  DataCell(Text(() {
                    final num? at = p?.lastModified ?? b.lastWrite;
                    return at == null ? 'never written' : '${clockWords(at)} · ${lake.ageWords(at)}';
                  }(), style: mono)),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// Beside the section: the layer picked, the buckets, the springs, the read-only keys.
class _LakePane extends StatelessWidget {
  const _LakePane({required this.lake, required this.picked, required this.onUnpick});
  final LakeWorkspace? lake;
  final String? picked;
  final VoidCallback onUnpick;

  Widget _caption(String text) => Padding(padding: const EdgeInsets.only(top: 18, bottom: 6), child: Text(text, style: GoogleFonts.ibmPlexMono(fontSize: 11, letterSpacing: 0.9, color: LivePalette.muted)));

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final LakeWorkspace? lake = this.lake;
    final LakeBucket? fresh = lake == null ? null : ([...lake.buckets.where((b) => b.lastWrite != null)]..sort((a, b) => b.lastWrite!.compareTo(a.lastWrite!))).firstOrNull;
    final String overline = ['DATALAKE', 'GARAGE${lake?.version == null ? '' : ' ${lake!.version}'}', if (lake != null && lake.nodes.isNotEmpty) '${lake.nodes.length} NODES'].join(' · ');
    final _Strata? strata = lake == null || lake.failed ? null : _Strata.of(lake);
    _Layer? pick;
    for (final l in strata?.layers ?? const <_Layer>[]) {
      if (l.id == picked) pick = l;
    }
    return Material(
      type: MaterialType.transparency,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
        children: [
          Row(
            children: [
              Expanded(child: Text(overline, style: GoogleFonts.ibmPlexMono(fontSize: 11, letterSpacing: 0.9, color: LivePalette.muted))),
              IconButton(tooltip: 'Close the pane (the section takes the width)', visualDensity: VisualDensity.compact, onPressed: state.togglePane, icon: const Icon(Icons.keyboard_double_arrow_right, size: 20)),
            ],
          ),
          Text(
            lake == null || lake.failed
                ? 'The lake was not read.'
                : '${bytesWords(lake.bytes)} settled.${fresh == null ? '' : ' ${fresh.name[0].toUpperCase()}${fresh.name.substring(1)} was fed ${lake.ageWords(fresh.lastWrite)}.'}',
            style: GoogleFonts.newsreader(fontSize: 30, height: 1.18, fontWeight: FontWeight.w500, letterSpacing: -0.3, color: LivePalette.ink),
          ),
          const SizedBox(height: 10),
          Text('Every consumer has its own key. The wells show what each may draw from or deposit into; pollers are springs that feed bronze.', style: GoogleFonts.archivo(fontSize: 14, height: 1.42, color: LivePalette.inkSoft)),
          if (pick != null && lake != null) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 8, 14),
              decoration: BoxDecoration(color: LivePalette.white, borderRadius: BorderRadius.circular(EstateShape.card), border: Border.all(color: LivePalette.ink, width: 1.5)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text('${pick.bucket.name} / ${pick.prefix?.prefix ?? '(whole bucket)'}', style: GoogleFonts.archivo(fontSize: 15, fontWeight: FontWeight.w600, color: LivePalette.ink))),
                      IconButton(tooltip: 'Let go of the layer', visualDensity: VisualDensity.compact, onPressed: onUnpick, icon: const Icon(Icons.close, size: 18)),
                    ],
                  ),
                  Text(pick.empty ? 'empty · never written' : '${pick.sub}${pick.prefix?.truncated ?? false ? ' (listing cut short: at least these)' : ''}', style: GoogleFonts.ibmPlexMono(fontSize: 12, color: LivePalette.ink)),
                  const SizedBox(height: 4),
                  Text(pick.lastWrite == null ? 'no write read' : 'last write ${clockWords(pick.lastWrite)} · ${lake.ageWords(pick.lastWrite)}', style: GoogleFonts.ibmPlexMono(fontSize: 12, color: LivePalette.muted)),
                  const SizedBox(height: 10),
                  Text('Deposits: ${[for (final g in pick.bucket.grants) if (g.write) g.key].join(', ').ifEmpty('no key')}', style: GoogleFonts.archivo(fontSize: 13, color: LivePalette.ink)),
                  Text('Draws: ${[for (final g in pick.bucket.grants) if (g.read && !g.write) g.key].join(', ').ifEmpty('no key')}', style: GoogleFonts.archivo(fontSize: 13, color: LivePalette.inkSoft)),
                ],
              ),
            ),
          ],
          if (lake != null && !lake.failed) ...[
            _caption(lake.bucketsCaption),
            for (final b in lake.buckets)
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                visualDensity: VisualDensity.compact,
                title: Text(b.name, style: GoogleFonts.archivo(fontSize: 14, fontWeight: FontWeight.w600, color: b.empty ? LivePalette.muted : LivePalette.ink)),
                subtitle: Text(b.sizeWords, style: GoogleFonts.ibmPlexMono(fontSize: 11.5, color: LivePalette.muted)),
                trailing: Text(b.lastWrite == null ? 'never' : clockWords(b.lastWrite), style: GoogleFonts.ibmPlexMono(fontSize: 12, color: LivePalette.ink)),
              ),
            _caption(lake.pollersCaption.replaceFirst('POLLERS', 'SPRINGS')),
            if (lake.pollers.isEmpty) Text('No pollers read.', style: GoogleFonts.archivo(fontSize: 13, color: LivePalette.muted)),
            for (final p in lake.pollers)
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                leading: Icon(p.failing ? Icons.error_outline : Icons.water_drop_outlined, color: p.failing ? LivePalette.ember : LivePalette.ink),
                title: Text(p.label, style: GoogleFonts.archivo(fontSize: 14, fontWeight: FontWeight.w600, color: LivePalette.ink)),
                subtitle: Text(
                  [p.scheduleWords, if (p.lastSuccessAt != null) 'last OK ${lake.ageWords(p.lastSuccessAt)}', if (p.late) 'late', if (p.suspended) 'suspended', if (p.active > 0) 'running now'].join(' · '),
                  style: GoogleFonts.archivo(fontSize: 12, color: p.failing || p.late ? LivePalette.emberDeep : LivePalette.muted),
                ),
                trailing: Text(p.lastJob?.status ?? '', style: GoogleFonts.ibmPlexMono(fontSize: 11.5, color: p.failing ? LivePalette.emberDeep : LivePalette.ink)),
              ),
            if (strata != null && strata.readers.isNotEmpty) ...[
              _caption('READ-ONLY KEYS · NOT DRAWN AS WELLS'),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final (k, buckets) in strata.readers)
                    Tooltip(
                      message: 'reads ${buckets.join(', ')}',
                      child: Chip(
                        label: Text('$k · ${buckets.length == lake.buckets.length ? 'all ${buckets.length}' : buckets.join(', ')}'),
                        backgroundColor: LivePalette.white,
                        side: const BorderSide(color: LivePalette.outline),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(EstateShape.control)),
                        labelStyle: GoogleFonts.archivo(fontSize: 12, color: LivePalette.ink),
                      ),
                    ),
                ],
              ),
            ],
            if (lake.endpoints != null && !lake.endpoints!.isEmpty) ...[
              _caption('ENDPOINTS'),
              if (lake.endpoints!.inCluster != null) Text('in cluster  ${lake.endpoints!.inCluster}', style: GoogleFonts.ibmPlexMono(fontSize: 11.5, color: LivePalette.ink)),
              for (final u in lake.endpoints!.lan) Text('LAN${lake.endpoints!.lanTransitional ? ' (transitional)' : ''}  $u', style: GoogleFonts.ibmPlexMono(fontSize: 11.5, color: LivePalette.inkSoft)),
            ],
          ],
        ],
      ),
    );
  }
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}
