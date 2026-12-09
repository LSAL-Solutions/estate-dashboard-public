import 'dart:math' as math;

import 'dart:ui' show ClipOp;

import 'package:flutter/scheduler.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/estate_theme.dart';
import '../console_state.dart';
import '../maps/map_viewport.dart';
import '../model/estate_data.dart';
import 'flow.dart';
import 'geometry.dart';
import 'glyph.dart';
import 'motion.dart';
import 'palette.dart';
import 'scene.dart';

/// Whether the map draws `n` dimmed: outside the environment or owner filter, off the
/// search, or (a cluster node selected) without a pod on that node.
bool dimsNode(ConsoleState state, ServiceNode n) {
  if (state.env != 'all' && n.env != state.env) return true;
  if (state.team != 'all' && n.owner != state.team) return true;
  if (state.search.isNotEmpty && !'${n.name} ${n.type} ${n.vendor}'.toLowerCase().contains(state.search.toLowerCase())) return true;
  // A cluster node selected: only what runs on it (a pod there, or a host-plane unit of it) stays lit.
  if (state.selectedK8sNode case final K8sNode node) {
    if (!n.runsOn(node.name) && n.group != 'host:${node.name}') return true;
  }
  return false;
}

/// Which map's camera the toolbar drives: each map owns its camera and registers it after its
/// first frame (two maps share the screen while one drills into the other).
class MapCameraHub extends ValueNotifier<MapCamera?> {
  MapCameraHub() : super(null);

  /// A map deregisters a frame after it leaves; by then the view holding the hub may be gone.
  bool get disposed => _disposed;
  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// The map's clock: seconds since it started and the step since the last frame.
class MapClock extends ChangeNotifier {
  double t = 3.2;
  double dt = 0;
  double _last = 0;

  void advance(double seconds) {
    dt = math.min(0.1, math.max(0.0, seconds - _last));
    _last = seconds;
    t = 3.2 + seconds;
    notifyListeners();
  }
}

/// A scene of the estate, drawn and moving: fields, fences, the bus and the lake as a static
/// layer; the traffic, the glyphs' status morphs and the selection as a layer painted every
/// frame on one clock. Taps select (the detail pane follows), hovers show the identity card,
/// a field's Open chip drills into its namespace. Pan, zoom, keys and the zoom group come from
/// [MapViewport].
class LiveMap extends StatefulWidget {
  const LiveMap({super.key, required this.scene, this.padding = EdgeInsets.zero, this.onOpenField, this.onOpenGlyph, this.boardChildren = const [], this.hub});

  final Scene scene;
  final EdgeInsets padding;
  final ValueChanged<SceneField>? onOpenField;

  /// A second tap on a selected glyph (or a well's tap) drills in.
  final ValueChanged<SceneGlyph>? onOpenGlyph;

  /// Widgets placed on the board in its own units (a pod's chambers), over the drawing.
  final List<Widget> boardChildren;

  /// Where this map's camera is announced to the right toolbar's zoom group; none = the
  /// viewport's own zoom group in its corner.
  final MapCameraHub? hub;

  @override
  State<LiveMap> createState() => _LiveMapState();
}

/// What the Layers menu has on, as the painters read it (a record: equal when the same).
typedef LiveLayers = ({bool pods, bool memory, bool readings, bool deploys, bool fences});

/// The layers on in [state] (`MapLayer.all`'s ids).
LiveLayers liveLayersOf(ConsoleState state) => (
      pods: state.layers.contains('pods'),
      memory: state.layers.contains('memory'),
      readings: state.layers.contains('readings'),
      deploys: state.layers.contains('deploys'),
      fences: state.layers.contains('fences'),
    );

class _LiveMapState extends State<LiveMap> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker((elapsed) => _clock.advance(elapsed.inMicroseconds / 1e6));
  final MapClock _clock = MapClock();
  final SpringBag _springs = SpringBag();
  final FlowEmitters _emitters = FlowEmitters();
  final MapCamera _camera = MapCamera();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.hub?.value = _camera;
    });
  }
  bool _reduce = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduce = MediaQuery.disableAnimationsOf(context);
    if (_reduce) {
      if (_ticker.isActive) _ticker.stop();
    } else if (!_ticker.isActive) {
      _ticker.start();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _clock.dispose();
    final MapCameraHub? hub = widget.hub;
    if (hub != null && hub.value == _camera) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!hub.disposed && hub.value == _camera) hub.value = null;
        _camera.dispose();
      });
    } else {
      _camera.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final Scene scene = widget.scene;
    final Set<FlowKind> hidden = {for (final k in FlowKind.values) if (state.flowsOff.contains(k.name)) k};
    final LiveLayers layers = liveLayersOf(state);
    final Set<String> dimmed = {for (final g in scene.glyphs) if (g.node != null && dimsNode(state, g.node!)) g.id};
    final ServiceNode? hover = state.hover == null ? null : EstateData.nodeOrNull(state.hover!);
    final SceneGlyph? hoverGlyph = hover == null ? null : scene.glyph(hover.id);
    return Semantics(
      label: 'Map of the estate: every service a glyph drawn by what it does to traffic, lines by kind of traffic, namespaces as fields',
      image: true,
      child: MapViewport(
        board: scene.size,
        controller: _camera,
        padding: widget.padding,
        showControls: widget.hub == null,
        contain: true,
        overlay: hoverGlyph == null ? null : _HoverCard(glyph: hoverGlyph, controller: _camera),
        child: Stack(
          children: [
            Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: _GroundPainter(scene, hidden, layers)))),
            Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _MotionPainter(scene: scene, clock: _clock, springs: _springs, emitters: _emitters, hidden: hidden, layers: layers, dimmed: dimmed, selected: state.nodePane ? state.sel : '', hover: state.hover, reduce: _reduce),
                ),
              ),
            ),
            ...widget.boardChildren,
            for (final g in scene.glyphs)
              Positioned(
                key: ValueKey('hit:${g.id}'),
                left: g.hitRect.left,
                top: g.hitRect.top,
                width: g.hitRect.width,
                height: g.hitRect.height + 14,
                child: Semantics(
                  label: g.selectable ? 'Select ${g.label.isEmpty ? g.id : g.label}, ${g.kind.label}' : 'Open ${g.label}',
                  button: true,
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () {
                      if (!g.selectable || (state.sel == g.id && state.nodePane)) {
                        widget.onOpenGlyph?.call(g);
                        return;
                      }
                      if (g.node != null) state.selectOnMap(g.node!.id);
                    },
                    onHover: g.node == null ? null : (h) => state.setHover(h ? g.node!.id : null),
                    onFocusChange: g.node == null ? null : (f) => state.setHover(f ? g.node!.id : null),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            for (final f in scene.fields)
              if (f.openable && widget.onOpenField != null)
                Positioned(
                  left: f.rect.right - 66,
                  top: f.rect.top + 5,
                  child: _OpenChip(label: 'Open', semantics: 'Open ${f.label.toLowerCase()}', onTap: () => widget.onOpenField!(f)),
                ),
          ],
        ),
      ),
    );
  }
}

class _OpenChip extends StatelessWidget {
  const _OpenChip({required this.label, required this.semantics, required this.onTap});
  final String label;
  final String semantics;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: semantics,
      button: true,
      child: Material(
        color: LivePalette.white,
        shape: const RoundedRectangleBorder(borderRadius: EstateShape.controlRadius, side: BorderSide(color: LivePalette.border)),
        child: InkWell(
          customBorder: EstateShape.controlBorder,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(9, 2, 4, 2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label, style: GoogleFonts.archivo(fontSize: 10.5, fontWeight: FontWeight.w600, color: LivePalette.ink)),
                const Icon(Icons.chevron_right, size: 14, color: LivePalette.ink),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The identity card beside a hovered glyph, in screen space (an M3 rich tooltip).
class _HoverCard extends StatelessWidget {
  const _HoverCard({required this.glyph, required this.controller});
  final SceneGlyph glyph;
  final TransformationController controller;

  @override
  Widget build(BuildContext context) {
    final ServiceNode? n = glyph.node;
    if (n == null) return const SizedBox.shrink();
    final String pods = n.pods == null ? '' : '${n.pods!.length} pod${n.pods!.length == 1 ? '' : 's'} · ${n.pods!.map((p) => p.node ?? '?').toSet().join(', ')}';
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, constraints) => ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            final Offset at = MatrixUtils.transformPoint(controller.value, glyph.center + Offset(glyph.radius + 14, -glyph.radius - 18));
            final double left = at.dx.clamp(6.0, math.max(6.0, constraints.maxWidth - 266));
            final double top = at.dy.clamp(6.0, math.max(6.0, constraints.maxHeight - 96));
            return Stack(
              children: [
                Positioned(
                  left: left,
                  top: top,
                  child: Material(
                    color: LivePalette.white,
                    elevation: 2,
                    shadowColor: Colors.black26,
                    surfaceTintColor: Colors.transparent,
                    borderRadius: BorderRadius.circular(EstateShape.card),
                    child: Container(
                      width: 260,
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        spacing: 2,
                        children: [
                          Text(n.name, style: GoogleFonts.archivo(fontSize: 14, fontWeight: FontWeight.w600, color: LivePalette.ink)),
                          Text('${glyph.kind.label} — ${glyph.kind.does}', style: GoogleFonts.archivo(fontSize: 12, color: LivePalette.inkSoft)),
                          if (pods.isNotEmpty) Text(pods, style: GoogleFonts.ibmPlexMono(fontSize: 10.5, color: LivePalette.muted)),
                          Text('${n.status} · ${n.namespace ?? n.group}${glyph.reading == null ? '' : ' · ${glyph.reading}'}', style: GoogleFonts.ibmPlexMono(fontSize: 10.5, color: LivePalette.muted)),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

// ---- the static layer: land, fences, the bus, the lake, the lines' beds, the words ----

class _GroundPainter extends CustomPainter {
  _GroundPainter(this.scene, this.hidden, this.layers);
  final Scene scene;
  final Set<FlowKind> hidden;
  final LiveLayers layers;

  static final Map<String, TextPainter> _text = {};

  static TextPainter _tp(String text, TextStyle style) {
    final String key = '${style.fontFamily}|${style.fontSize}|${style.fontWeight}|${style.color?.toARGB32()}|${style.letterSpacing}|$text';
    return _text.putIfAbsent(key, () => TextPainter(text: TextSpan(text: text, style: style), textDirection: TextDirection.ltr)..layout());
  }

  static TextStyle _style(SceneTextStyle s) => switch (s) {
        SceneTextStyle.fieldLabel => GoogleFonts.ibmPlexMono(fontSize: 9.5, letterSpacing: 1.1, color: LivePalette.muted),
        SceneTextStyle.clusterLabel => GoogleFonts.ibmPlexMono(fontSize: 9.5, letterSpacing: 1.1, fontWeight: FontWeight.w500, color: LivePalette.ink),
        SceneTextStyle.caption => GoogleFonts.ibmPlexMono(fontSize: 9, letterSpacing: 0.8, color: LivePalette.muted),
        SceneTextStyle.flowLabel => GoogleFonts.ibmPlexMono(fontSize: 8.5, color: LivePalette.muted),
      };

  static void paintText(Canvas canvas, Offset at, String text, TextStyle style, {TextAlign align = TextAlign.left, double rotate = 0, bool baseline = true}) {
    final TextPainter tp = _tp(text, style);
    final double dx = switch (align) { TextAlign.center => -tp.width / 2, TextAlign.right || TextAlign.end => -tp.width, _ => 0 };
    final double dy = baseline ? -tp.computeDistanceToActualBaseline(TextBaseline.alphabetic) : 0;
    if (rotate == 0) {
      tp.paint(canvas, at + Offset(dx, dy));
    } else {
      canvas.save();
      canvas.translate(at.dx, at.dy);
      canvas.rotate(rotate);
      tp.paint(canvas, Offset(dx, dy));
      canvas.restore();
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final Paint hairline = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = LivePalette.hair;
    // the cluster: the heavy border bills and isolates
    if (scene.cluster != null) {
      canvas.drawRRect(RRect.fromRectAndRadius(scene.cluster!, const Radius.circular(EstateShape.card)), Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = LivePalette.ink);
    }
    if (scene.bandRect != null) canvas.drawRRect(RRect.fromRectAndRadius(scene.bandRect!, const Radius.circular(EstateShape.card)), Paint()..color = LivePalette.quiet);
    // namespaces as fields; their fences hatched where traffic enters, with gates
    for (final f in scene.fields) {
      final RRect rr = RRect.fromRectAndRadius(f.rect, const Radius.circular(EstateShape.card));
      canvas.drawRRect(rr, Paint()..color = f.fill);
      canvas.drawRRect(rr, hairline);
      if (!layers.fences) {
        // the fences off: the field's plain land
      } else if (f.fenceAll) {
        _fenceAll(canvas, f);
      } else if (f.fenced) {
        _fence(canvas, f);
      }
      paintText(canvas, f.rect.topLeft + const Offset(12, 16), f.label, _style(SceneTextStyle.fieldLabel));
    }
    // the bus: a tube that holds messages; the double outline says replicated
    final SceneTube? tube = scene.tube;
    if (tube != null) {
      canvas.drawRRect(RRect.fromRectAndRadius(tube.rect.inflate(4), Radius.circular(tube.rect.width / 2 + 4)), Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = LivePalette.ink.withValues(alpha: 0.35));
      final RRect body = RRect.fromRectAndRadius(tube.rect, Radius.circular(tube.rect.width / 2));
      canvas.drawRRect(body, Paint()..color = LivePalette.quiet);
      canvas.drawRRect(body, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = LivePalette.ink.withValues(alpha: 0.85));
      final double ly = tube.rect.bottom - 70;
      paintText(canvas, Offset(tube.rect.center.dx + 3.5, ly), tube.label, GoogleFonts.ibmPlexMono(fontSize: 9, letterSpacing: 1.2, fontWeight: FontWeight.w500, color: LivePalette.ink), align: TextAlign.center, rotate: -math.pi / 2, baseline: false);
    }
    // the lake's layers
    for (final b in scene.strata) {
      final RRect rr = RRect.fromRectAndRadius(b.rect, const Radius.circular(EstateShape.bar));
      canvas.drawRRect(rr, Paint()..color = b.fill);
      if (b.hatched) _hatch(canvas, b.rect, LivePalette.ink.withValues(alpha: 0.25));
      canvas.drawRRect(rr, hairline);
      if (b.rect.height >= 14) paintText(canvas, Offset(b.rect.left + 10, b.rect.center.dy + 3), b.label, GoogleFonts.ibmPlexMono(fontSize: 8.5, letterSpacing: 0.5, color: LivePalette.ink));
    }
    // the lines' beds, under everything that moves
    for (final f in scene.flows) {
      if (hidden.contains(f.kind)) continue;
      FlowArt.paintBase(canvas, f);
    }
    // the words
    for (final t in scene.texts) {
      // a pod's readings around it are readings like a glyph's
      if (t.style == SceneTextStyle.flowLabel && !layers.readings) continue;
      paintText(canvas, t.at, t.text, _style(t.style), align: t.align, rotate: t.rotate);
    }
    for (final g in scene.glyphs) {
      final TextStyle name = GoogleFonts.archivo(fontSize: g.radius > 12 ? 10.5 : 9.5, fontWeight: FontWeight.w500, color: g.status == GlyphStatus.fail ? LivePalette.emberDeep : LivePalette.ink);
      if (g.label.isNotEmpty) {
        final double y = g.labelAbove ? g.center.dy - g.radius - 10 : g.center.dy + g.radius + (g.radius > 12 ? 21 : 19);
        _halo(canvas, Offset(g.center.dx, y), g.label, name);
        if (g.sub != null) _halo(canvas, Offset(g.center.dx, y + 13), g.sub!, GoogleFonts.ibmPlexMono(fontSize: 9, color: LivePalette.muted));
      }
      if (g.reading != null && layers.readings) _halo(canvas, g.center + Offset(g.radius + 3, -g.radius - 5), g.reading!, GoogleFonts.ibmPlexMono(fontSize: 9, color: LivePalette.muted), align: TextAlign.left);
    }
  }

  void _halo(Canvas canvas, Offset at, String text, TextStyle style, {TextAlign align = TextAlign.center}) {
    final TextStyle haloStyle = style.copyWith(foreground: Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeJoin = StrokeJoin.round
      ..color = LivePalette.white.withValues(alpha: 0.9), color: null);
    paintText(canvas, at, text, haloStyle, align: align);
    paintText(canvas, at, text, style, align: align);
  }

  void _fence(Canvas canvas, SceneField f) {
    final Rect band = Rect.fromLTWH(f.rect.left, f.rect.top + 12, 5, f.rect.height - 24);
    canvas.save();
    canvas.clipRect(band);
    for (final g in f.fenceGates) {
      canvas.clipRect(Rect.fromLTRB(band.left - 1, g - 8, band.right + 1, g + 8), clipOp: ClipOp.difference);
    }
    _hatch(canvas, band, LivePalette.ink.withValues(alpha: 0.55));
    canvas.restore();
    final Paint tick = Paint()
      ..strokeWidth = 1.5
      ..color = LivePalette.ink;
    for (final g in f.fenceGates) {
      canvas.drawLine(Offset(band.left - 1, g - 8), Offset(band.right + 1, g - 8), tick);
      canvas.drawLine(Offset(band.left - 1, g + 8), Offset(band.right + 1, g + 8), tick);
    }
  }

  /// A fence all round the field: hatched bands on every side, opened by a gate wherever a
  /// line crosses, the gate's posts drawn in ink.
  void _fenceAll(Canvas canvas, SceneField f) {
    const double w = 6;
    final Rect r = f.rect;
    final List<Rect> bands = [
      Rect.fromLTWH(r.left, r.top + 16, w, r.height - 32),
      Rect.fromLTWH(r.right - w, r.top + 16, w, r.height - 32),
      Rect.fromLTWH(r.left + 16, r.top, r.width - 32, w),
      Rect.fromLTWH(r.left + 16, r.bottom - w, r.width - 32, w),
    ];
    final Paint post = Paint()
      ..strokeWidth = 1.6
      ..color = LivePalette.ink;
    for (final band in bands) {
      canvas.save();
      canvas.clipRect(band);
      for (final g in f.gatePoints) {
        canvas.clipRect(Rect.fromCenter(center: g, width: 16, height: 16), clipOp: ClipOp.difference);
      }
      _hatch(canvas, band, LivePalette.ink.withValues(alpha: 0.5));
      canvas.restore();
    }
    for (final g in f.gatePoints) {
      final bool vertical = (g.dx - r.left).abs() < 8 || (g.dx - r.right).abs() < 8;
      if (vertical) {
        final double x0 = (g.dx - r.left).abs() < 8 ? r.left : r.right - w;
        canvas.drawLine(Offset(x0 - 1, g.dy - 8), Offset(x0 + w + 1, g.dy - 8), post);
        canvas.drawLine(Offset(x0 - 1, g.dy + 8), Offset(x0 + w + 1, g.dy + 8), post);
      } else {
        final double y0 = (g.dy - r.top).abs() < 8 ? r.top : r.bottom - w;
        canvas.drawLine(Offset(g.dx - 8, y0 - 1), Offset(g.dx - 8, y0 + w + 1), post);
        canvas.drawLine(Offset(g.dx + 8, y0 - 1), Offset(g.dx + 8, y0 + w + 1), post);
      }
    }
  }

  void _hatch(Canvas canvas, Rect r, Color color) {
    canvas.save();
    canvas.clipRect(r);
    final Paint p = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (double x = r.left - r.height; x < r.right + r.height; x += 5) {
      canvas.drawLine(Offset(x, r.bottom), Offset(x + r.height, r.top), p);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GroundPainter old) => old.scene != scene || old.layers != layers || old.hidden.length != hidden.length || !old.hidden.containsAll(hidden);
}

// ---- the moving layer ----

class _MotionPainter extends CustomPainter {
  _MotionPainter({required this.scene, required this.clock, required this.springs, required this.emitters, required this.hidden, required this.layers, required this.dimmed, required this.selected, required this.hover, required this.reduce}) : super(repaint: clock);

  final Scene scene;
  final MapClock clock;
  final SpringBag springs;

  /// The dots on every line, kept from frame to frame (and across new readings).
  final FlowEmitters emitters;
  final Set<FlowKind> hidden;
  final LiveLayers layers;
  final Set<String> dimmed;
  final String selected;
  final String? hover;
  final bool reduce;

  static final Expando<Path> _icons = Expando<Path>('glyphIcon');
  static final Expando<Map<FlowKind, double>> _units = Expando<Map<FlowKind, double>>('dotUnits');
  static final Expando<Path> _dashed = Expando<Path>('idleShape');

  @override
  void paint(Canvas canvas, Size size) {
    final double t = clock.t, dt = clock.dt;
    // fresh deposits glow on the lake's layers
    for (final b in hidden.contains(FlowKind.storage) ? const <StratumBand>[] : scene.strata) {
      final double? m = b.freshMinutes;
      if (m == null || m > 180) continue;
      final double s = math.max(0.15, 1 - m / 180), pulse = 0.5 + 0.5 * math.sin(t * 2.2 + b.rect.top);
      canvas.drawLine(b.rect.topLeft + const Offset(3, 1.2), b.rect.topRight + const Offset(-3, 1.2), Paint()
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..color = LivePalette.brass.withValues(alpha: s * (0.35 + 0.45 * pulse)));
    }
    // traffic, counted: a dot is [units] of its kind (one request, twenty messages…), sent at the
    // line's measured rate; messages ride the whole way across the bus, the lines they ride drawn
    // still. A line whose traffic stops (or goes unread) sends no more, and the dots already out
    // finish their way.
    final Map<FlowKind, double> units = _units[scene] ??= FlowArt.unitsOf(scene.flows);
    for (final f in scene.flows.followedBy(scene.transits)) {
      if (hidden.contains(f.kind) || f.relayed) continue;
      if (dimmed.contains(f.from) && dimmed.contains(f.to)) continue;
      if (f.kind == FlowKind.deploy) {
        FlowArt.paintRibbon(canvas, f, t);
        continue;
      }
      emitters.paint(canvas, f, t, math.max(0, f.rate ?? 0) / (units[f.kind] ?? 1));
    }
    // a deploy landing: a sea halo that breathes around the workload, the phase beside it
    for (final MapEntry(key: id, value: word) in layers.deploys ? scene.deploying.entries : const <MapEntry<String, String>>[]) {
      final SceneGlyph? g = scene.glyph(id);
      if (g == null) continue;
      final double p = reduce ? 0.5 : 0.5 + 0.5 * math.sin(t * 3);
      canvas.drawCircle(g.center, g.radius + 9 + 3 * p, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..color = LivePalette.sea.withValues(alpha: 0.35 + 0.35 * p));
      canvas.drawCircle(g.center, g.radius + 5, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = LivePalette.sea);
      _GroundPainter.paintText(canvas, g.center + Offset(0, -g.radius - 16), word, GoogleFonts.ibmPlexMono(fontSize: 8.5, fontWeight: FontWeight.w500, letterSpacing: 0.6, color: LivePalette.sea), align: TextAlign.center);
    }
    // glyphs
    for (final g in scene.glyphs) {
      _glyph(canvas, g, t, dt);
    }
  }

  void _glyph(Canvas canvas, SceneGlyph g, double t, double dt) {
    final bool dim = dimmed.contains(g.id);
    if (dim) canvas.saveLayer(g.hitRect.inflate(20), Paint()..color = const Color(0x40000000));
    final (double amp, double sharp, double pill) = morphOf(g.status);
    final double a = springs.step('${g.id}:a', amp, dt, MotionSpring.spatialFast, snap: reduce);
    final double p = springs.step('${g.id}:p', sharp, dt, MotionSpring.spatial, snap: reduce);
    final double q = springs.step('${g.id}:q', pill, dt, MotionSpring.spatial, snap: reduce);
    final double r = g.radius * (g.breathe && !reduce ? 1 + 0.03 * math.sin(t * 2.1 + g.center.dx * 0.05) : 1);
    final Color stroke = g.ghost ? LivePalette.muted : statusStroke(g.status);
    final bool selectedHere = g.node != null && g.node!.id == selected;
    // the selection ring, in ink
    if (selectedHere) {
      canvas.drawCircle(g.center, g.radius + 14, Paint()..color = LivePalette.white);
      canvas.drawCircle(g.center, g.radius + 14, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..color = LivePalette.ink);
    } else if (hover != null && g.node?.id == hover) {
      canvas.drawCircle(g.center, g.radius + 12, Paint()..color = LivePalette.ink.withValues(alpha: 0.08));
    }
    // saturation ring: memory against the limit
    if (layers.memory && g.status != GlyphStatus.idle && !g.ghost) {
      canvas.drawCircle(g.center, g.radius + 4, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = LivePalette.hair);
      final double? sat = g.sat;
      if (sat != null) {
        final Color c = sat >= 0.9 ? LivePalette.ember : sat >= 0.7 ? LivePalette.brass : LivePalette.ink;
        canvas.drawArc(Rect.fromCircle(center: g.center, radius: g.radius + 4), -math.pi / 2, math.max(0.1, sat * math.pi * 2), false, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..color = c);
      }
    }
    // the container: its shape is its status, morphing on a spring
    final bool settledIdle = g.status == GlyphStatus.idle && (q - 1).abs() < 0.01;
    final Path shape = settledIdle ? (_dashed[g] ??= dashPath(statusShape(g.center, g.radius, pill: 1), 3, 2.5)) : statusShape(g.center, r, amp: a, sharp: p, pill: q, rot: g.status == GlyphStatus.fail ? t * 0.6 : g.status == GlyphStatus.warn ? t * 0.12 : 0, points: g.radius > 20 ? 160 : 96);
    if (!settledIdle) canvas.drawPath(shape, Paint()..color = g.ghost ? LivePalette.paper : statusFill(g.status));
    if (settledIdle) canvas.drawPath(statusShape(g.center, g.radius, pill: 1), Paint()..color = LivePalette.paper);
    canvas.drawPath(shape, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeJoin = StrokeJoin.round
      ..color = stroke);
    // the icon: what it does to the flow
    if (!g.iconless) {
      canvas.drawPath(
          _icons[g] ??= iconAt(g.kind, g.center, g.radius * 0.6),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.35
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..color = stroke);
    }
    // pods: one dot each, in the colour of the node it runs on
    final int n = layers.pods ? g.pods.length : 0;
    for (int i = 0; i < n; i++) {
      final double span = math.min(80, 24.0 * (n - 1));
      final double ang = (90 + (n > 1 ? -span / 2 + span * i / (n - 1) : 0)) * math.pi / 180;
      final Offset c = g.center + Offset(math.cos(ang), math.sin(ang)) * (g.radius + 8);
      canvas.drawCircle(c, g.radius > 12 ? 2.6 : 2.1, Paint()..color = LivePalette.white);
      canvas.drawCircle(c, g.radius > 12 ? 2.0 : 1.6, Paint()..color = LivePalette.node(g.pods[i]));
    }
    // a well's member count
    if (layers.pods && g.count != null && g.count! > 1) {
      final Offset c = g.center + Offset(g.radius * 0.85, -g.radius * 0.85);
      canvas.drawCircle(c, 6.5, Paint()..color = LivePalette.ink);
      _GroundPainter.paintText(canvas, c + const Offset(0, -6), '${g.count}', GoogleFonts.archivo(fontSize: 8.5, fontWeight: FontWeight.w600, color: LivePalette.white), align: TextAlign.center, baseline: false);
    }
    if (dim) canvas.restore();
  }

  @override
  bool shouldRepaint(_MotionPainter old) => old.scene != scene || old.layers != layers || old.selected != selected || old.hover != hover || old.hidden.length != hidden.length || old.dimmed.length != dimmed.length || old.reduce != reduce;
}
