import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/estate_theme.dart';
import '../live/board.dart';
import '../live/flow.dart';
import '../live/geometry.dart';
import '../live/glyph.dart';
import '../live/palette.dart';
import '../live/scene.dart';

/// The key as an M3 modal side sheet from the right: what a glyph is made of, the status
/// shapes, every symbol by what it does to the flow, one line per kind of traffic, borders by
/// rank, the colour roles and the motion tokens — each drawn by the painters the maps use.
Future<void> showKeySheet(BuildContext context) => showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close the key',
      barrierColor: Colors.black.withValues(alpha: 0.32),
      transitionDuration: const Duration(milliseconds: 420),
      pageBuilder: (context, _, _) => const Align(alignment: Alignment.centerRight, child: _KeySheet()),
      transitionBuilder: (context, animation, _, child) => SlideTransition(
        position: Tween(begin: const Offset(1, 0), end: Offset.zero).animate(CurvedAnimation(parent: animation, curve: Easing.emphasizedDecelerate, reverseCurve: Easing.emphasizedAccelerate)),
        child: child,
      ),
    );

class _KeySheet extends StatefulWidget {
  const _KeySheet();

  @override
  State<_KeySheet> createState() => _KeySheetState();
}

class _KeySheetState extends State<_KeySheet> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker((e) => _t.value = e.inMicroseconds / 1e6);
  final ValueNotifier<double> _t = ValueNotifier(3.2);
  final BoardLabels _labels = BoardLabels();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!MediaQuery.disableAnimationsOf(context) && !_ticker.isActive) _ticker.start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _t.dispose();
    _labels.dispose();
    super.dispose();
  }

  Widget _caption(String text) => Padding(padding: const EdgeInsets.only(top: 22, bottom: 8), child: Text(text, style: GoogleFonts.ibmPlexMono(fontSize: 11, letterSpacing: 0.9, color: LivePalette.muted)));

  Widget _draw(double height, void Function(Canvas canvas, Size size, double t) paint) => SizedBox(
        height: height,
        child: ValueListenableBuilder<double>(valueListenable: _t, builder: (context, t, _) => CustomPaint(painter: _Fn(paint, t), size: Size.infinite)),
      );

  @override
  Widget build(BuildContext context) {
    final double w = math.min(440, MediaQuery.sizeOf(context).width - 24);
    return Material(
      color: LivePalette.paper,
      elevation: 1,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.horizontal(left: Radius.circular(EstateShape.pane))),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: w,
        height: double.infinity,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 28),
          children: [
            Row(
              children: [
                Expanded(child: Text('Key', style: GoogleFonts.newsreader(fontSize: 32, fontWeight: FontWeight.w500, color: LivePalette.ink))),
                IconButton(tooltip: 'Close the key', onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close)),
              ],
            ),
            Text('Every mark on the maps is drawn by what it does to the flow. Colour never carries a meaning alone: a shape or a line says it too.', style: GoogleFonts.archivo(fontSize: 14, height: 1.42, color: LivePalette.inkSoft)),

            _caption('A GLYPH, IN THREE LAYERS'),
            _draw(150, (canvas, size, t) {
              final Offset c = Offset(70, size.height / 2);
              canvas.drawArc(Rect.fromCircle(center: c, radius: 40), -math.pi / 2, 2 * math.pi * 0.62, false, boardStroke(LivePalette.ink, 3));
              canvas.drawCircle(c, 40, boardStroke(LivePalette.hair, 1));
              final Path shape = statusShape(c, 30, amp: 0.085, sharp: 1.4, rot: t * 0.12);
              canvas.drawPath(shape, Paint()..color = LivePalette.brassSoft);
              canvas.drawPath(shape, boardStroke(LivePalette.brass, 1.6));
              canvas.drawPath(iconAt(GlyphKind.basin, c, 16), boardStroke(LivePalette.ink, 1.5));
              for (int i = 0; i < 3; i++) {
                canvas.drawCircle(c + Offset(-10.0 + i * 10, 52), 2.4, Paint()..color = LivePalette.node(i));
              }
              _labels.draw(canvas, c + const Offset(-40, -54), '120 rps', size: 10);
              _labels.draw(canvas, c + const Offset(40, -54), '84 ms', size: 10, align: TextAlign.right);
              _labels.draw(canvas, c + const Offset(0, 66), 'an example', size: 9.5, color: LivePalette.muted, align: TextAlign.center);
              double y = 30;
              for (final (head, line) in [
                ('icon', 'the kind: what it does to the flow'),
                ('shape', 'health, morphing on a spring'),
                ('ring', 'saturation: memory against its limit'),
                ('dots', 'its pods, coloured by node'),
                ('readings', 'requests and latency, fixed corners'),
              ]) {
                _labels.draw(canvas, Offset(150, y), head, size: 12, weight: FontWeight.w600, mono: false);
                _labels.draw(canvas, Offset(214, y), line, size: 11.5, mono: false, color: LivePalette.inkSoft);
                y += 22;
              }
            }),

            _caption('STATUS · THE SHAPE, NOT ONLY THE COLOUR'),
            _draw(100, (canvas, size, t) {
              final double step = size.width / 4;
              for (final (i, (s, label, means, fill, ink)) in [
                (GlyphStatus.ok, 'circle', 'ok', LivePalette.white, LivePalette.ink),
                (GlyphStatus.warn, 'soft burst', 'degraded', LivePalette.brassSoft, LivePalette.brass),
                (GlyphStatus.fail, 'burst', 'failing', LivePalette.emberContainer, LivePalette.ember),
                (GlyphStatus.idle, 'dashed pill', 'idle', LivePalette.paper, LivePalette.muted),
              ].indexed) {
                final Offset c = Offset(step * (i + 0.5), 34);
                final (double amp, double sharp, double pill) = morphOf(s);
                final Path p = statusShape(c, 22, amp: amp, sharp: sharp, pill: pill, rot: s == GlyphStatus.ok || s == GlyphStatus.idle ? 0 : t * 0.15);
                canvas.drawPath(p, Paint()..color = fill);
                canvas.drawPath(s == GlyphStatus.idle ? dashPath(p, 3, 3) : p, boardStroke(ink, 1.6));
                _labels.draw(canvas, c + const Offset(0, 38), label, size: 10, align: TextAlign.center, color: LivePalette.ink);
                _labels.draw(canvas, c + const Offset(0, 52), means, size: 10, align: TextAlign.center, color: LivePalette.muted);
              }
            }),

            _caption('SYMBOLS · BY WHAT THEY DO TO THE FLOW'),
            for (final k in GlyphKind.values)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  spacing: 14,
                  children: [
                    SizedBox(
                      width: 36,
                      height: 36,
                      child: CustomPaint(
                        painter: _Fn((canvas, size, _) {
                          final Offset c = size.center(Offset.zero);
                          canvas.drawCircle(c, 16, Paint()..color = LivePalette.white);
                          canvas.drawCircle(c, 16, boardStroke(LivePalette.ink, 1.4));
                          canvas.drawPath(iconAt(k, c, 9.5), boardStroke(LivePalette.ink, 1.3));
                        }, 0),
                      ),
                    ),
                    SizedBox(width: 96, child: Text(k.label, style: GoogleFonts.archivo(fontSize: 13.5, fontWeight: FontWeight.w600, color: LivePalette.ink))),
                    Expanded(child: Text(k.does, style: GoogleFonts.archivo(fontSize: 13, color: LivePalette.inkSoft))),
                  ],
                ),
              ),

            _caption('LINES · ONE STYLE PER KIND OF TRAFFIC'),
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'Dots move at the traffic measured on the line: one dot per request below one a second, more on a log scale above. A line with no dots carries nothing that is measured. A line measured on its own carries its own rate; any other line shares what is left of its callee\'s measured inflow.',
                style: GoogleFonts.archivo(fontSize: 13, height: 1.4, color: LivePalette.inkSoft),
              ),
            ),
            for (final (kind, words) in const [
              (FlowKind.request, 'solid; dots run toward the callee'),
              (FlowKind.inference, 'thick; a pulse per request to a GPU arm'),
              (FlowKind.message, 'dashed; hollow dots, held in the bus as it fills'),
              (FlowKind.storage, 'dots slow down and settle into the lake after a write'),
              (FlowKind.lookup, 'dotted; drawn still until lookups are measured'),
              (FlowKind.replication, 'a double line between copies'),
              (FlowKind.deploy, 'a ribbon front into the namespace, gone when Ready'),
            ])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  spacing: 14,
                  children: [
                    SizedBox(
                      width: 120,
                      child: _draw(24, (canvas, size, t) {
                        // the key's lines carry a nominal rate (two a second) so they move
                        final SceneFlow f = _flows[kind] ??= SceneFlow(from: 'a', to: 'b', kind: kind, points: [const Offset(6, 12), const Offset(114, 12)], bursty: kind == FlowKind.message, rate: kind == FlowKind.lookup ? null : 2);
                        FlowArt.paintBase(canvas, f);
                        FlowArt.paintParticles(canvas, f, t);
                      }),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(kind.label, style: GoogleFonts.archivo(fontSize: 13.5, fontWeight: FontWeight.w600, color: LivePalette.ink)),
                          Text(words, style: GoogleFonts.archivo(fontSize: 12.5, color: LivePalette.inkSoft)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

            _caption('BORDERS · BY RANK'),
            _draw(84, (canvas, size, _) {
              final double third = size.width / 3;
              canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(6, 8, third - 18, 44), const Radius.circular(EstateShape.card)), boardStroke(LivePalette.ink, 2.4));
              canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(third + 6, 8, third - 18, 44), const Radius.circular(EstateShape.card)), Paint()..color = LivePalette.fieldLab);
              final Rect fence = Rect.fromLTWH(2 * third + 6, 8, third - 18, 44);
              canvas.drawRRect(RRect.fromRectAndRadius(fence, const Radius.circular(EstateShape.card)), Paint()..color = LivePalette.field);
              canvas.save();
              canvas.clipRRect(RRect.fromRectAndRadius(fence, const Radius.circular(EstateShape.card)));
              final Path ring = Path()..addRRect(RRect.fromRectAndRadius(fence.deflate(1), const Radius.circular(EstateShape.card - 1)));
              canvas.drawPath(dashPath(ring, 2, 3), boardStroke(LivePalette.ink.withValues(alpha: 0.7), 3));
              canvas.restore();
              canvas.drawCircle(Offset(fence.left, fence.center.dy), 4, Paint()..color = LivePalette.white);
              canvas.drawCircle(Offset(fence.left, fence.center.dy), 4, boardStroke(LivePalette.ink, 1.4));
              _labels.draw(canvas, Offset(third / 2 - 6, 68), 'the cluster', size: 10, align: TextAlign.center, color: LivePalette.inkSoft);
              _labels.draw(canvas, Offset(third * 1.5 - 6, 68), 'a namespace', size: 10, align: TextAlign.center, color: LivePalette.inkSoft);
              _labels.draw(canvas, Offset(third * 2.5 - 6, 68), 'a policy fence · gate', size: 10, align: TextAlign.center, color: LivePalette.inkSoft);
            }),

            _caption('COLOUR ROLES'),
            for (final (color, name, words) in const [
              (LivePalette.ink, 'Ink · primary', 'everything at rest, and the selection ring'),
              (LivePalette.tonal, 'Tonal · secondary container', 'what is selected in a control'),
              (LivePalette.sea, 'Sea · tertiary', 'actors: the analyst, deploys, the golden path'),
              (LivePalette.brass, 'Brass · warning', 'degraded, late, fresh deposits'),
              (LivePalette.ember, 'Ember · error', 'failure and refusal, nothing else'),
            ])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  spacing: 12,
                  children: [
                    Container(width: 28, height: 28, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(EstateShape.control))),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(name, style: GoogleFonts.archivo(fontSize: 13.5, fontWeight: FontWeight.w600, color: LivePalette.ink)),
                          Text(words, style: GoogleFonts.archivo(fontSize: 12.5, color: LivePalette.inkSoft)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                spacing: 8,
                children: [
                  for (int i = 0; i < 3; i++) ...[
                    Container(width: 12, height: 12, decoration: BoxDecoration(color: LivePalette.node(i), shape: BoxShape.circle)),
                    Text('spark${i + 1}', style: GoogleFonts.ibmPlexMono(fontSize: 11.5, color: LivePalette.ink)),
                    const SizedBox(width: 6),
                  ],
                ],
              ),
            ),

            _caption('MOTION · M3 SPRINGS (DAMPING / STIFFNESS)'),
            for (final (token, use) in const [
              ('spatial fast 0.6 / 800', 'status morphs, the new pod arriving'),
              ('spatial 0.8 / 380', 'zoom, sheets, the analyst opening'),
              ('spatial slow 0.8 / 200', 'the deploy ribbon'),
              ('standard 0.9 / 700', 'closing without overshoot'),
              ('effects 1 / 1600', 'colour and opacity, never overshooting'),
            ])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    SizedBox(width: 176, child: Text(token, style: GoogleFonts.ibmPlexMono(fontSize: 11.5, color: LivePalette.ink))),
                    Expanded(child: Text(use, style: GoogleFonts.archivo(fontSize: 12.5, color: LivePalette.inkSoft))),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            Text('With reduced motion on, particles hold still and morphs land at once.', style: GoogleFonts.archivo(fontSize: 12, color: LivePalette.muted)),
          ],
        ),
      ),
    );
  }

  final Map<FlowKind, SceneFlow> _flows = {};
}

class _Fn extends CustomPainter {
  _Fn(this.fn, this.t);
  final void Function(Canvas canvas, Size size, double t) fn;
  final double t;

  @override
  void paint(Canvas canvas, Size size) => fn(canvas, size, t);

  @override
  bool shouldRepaint(_Fn old) => old.t != t;
}
