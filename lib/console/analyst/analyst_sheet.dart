import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/estate_theme.dart';
import '../console_state.dart';
import '../live/motion.dart';
import '../live/palette.dart';
import '../model/estate_data.dart';
import 'analyst_run.dart';

/// Where the analyst sheet grows from: the alert chip in the top bar wears this key.
class AnalystAnchor {
  const AnalystAnchor._();
  static final GlobalKey chip = GlobalKey(debugLabel: 'alert chip');
}

/// The analyst over the frame: when [ConsoleState.analystFor] names a node, the alert chip (or
/// the button that asked) grows into a sheet over the supporting pane — M3's container transform:
/// one container moving and resizing on a spatial spring, the chip's face fading out and the
/// sheet's content, laid out at its final size, fading in. Closing reverses it into the chip.
class AnalystLayer extends StatefulWidget {
  const AnalystLayer({super.key, required this.target});

  /// The open sheet's rect in the frame.
  final Rect target;

  @override
  State<AnalystLayer> createState() => _AnalystLayerState();
}

class _AnalystLayerState extends State<AnalystLayer> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController.unbounded(vsync: this);
  String? _for;
  AnalystRun? _run;
  Rect? _from;
  bool _closing = false;

  @override
  void dispose() {
    _c.dispose();
    _run?.dispose();
    super.dispose();
  }

  /// A global rect, or the alert chip's, in this layer's coordinates.
  Rect? _local(Rect? global) {
    final RenderBox? me = context.findRenderObject() as RenderBox?;
    if (me == null || !me.hasSize) return null;
    if (global != null) return me.globalToLocal(global.topLeft) & global.size;
    final RenderBox? chip = AnalystAnchor.chip.currentContext?.findRenderObject() as RenderBox?;
    if (chip == null || !chip.attached || !chip.hasSize) return null;
    return chip.localToGlobal(Offset.zero, ancestor: me) & chip.size;
  }

  void _sync(ConsoleState state) {
    final String? want = state.analystFor;
    final bool reduce = MediaQuery.disableAnimationsOf(context);
    if (want != null && want != _for) {
      // open (or switch to another node): a fresh run, grown from where it was asked
      _run?.dispose();
      final ServiceNode? node = EstateData.nodes.where((n) => n.id == want).firstOrNull;
      _run = node == null ? null : (AnalystRun(api: state.api, node: node)..start());
      setState(() {
        _for = want;
        _closing = false;
        _from = _local(state.analystFrom);
      });
      if (reduce) {
        _c.value = 1;
      } else {
        _c.value = 0;
        _c.animateWith(SpringSimulation(MotionSpring.spatial.description, 0, 1, 0));
      }
    } else if (want == null && _for != null && !_closing) {
      // close: back into the chip if it is still there, else shrink where it started
      _closing = true;
      _from = _local(null) ?? _from;
      void done() {
        if (!mounted || !_closing) return;
        setState(() {
          _for = null;
          _closing = false;
          _run?.dispose();
          _run = null;
        });
      }

      if (reduce) {
        _c.value = 0;
        done();
      } else {
        _c.animateWith(SpringSimulation(MotionSpring.standard.description, _c.value, 0, 0)).whenComplete(done);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    if (state.analystFor != _for && !(state.analystFor == null && _closing)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _sync(ConsoleScope2.of(context));
      });
    }
    final AnalystRun? run = _run;
    if (_for == null || run == null) return const SizedBox.shrink();
    final Rect target = widget.target;
    final bool alerting = run.node.alerting;
    final Rect from = _from ?? Rect.fromLTWH(target.right - 132, target.top - 54, 120, 36);
    final Color chipColor = alerting ? LivePalette.emberContainer : LivePalette.seaContainer;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final double t = _c.value, tc = t.clamp(0.0, 1.0);
        final Rect r = Rect.lerp(from, target, t)!;
        return Stack(
          children: [
            Positioned.fromRect(
              rect: r,
              child: Material(
                color: Color.lerp(chipColor, LivePalette.low, (tc / 0.6).clamp(0.0, 1.0)),
                elevation: lerpDouble(0, 3, tc)!,
                shadowColor: Colors.black38,
                surfaceTintColor: Colors.transparent,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(lerpDouble(EstateShape.control, EstateShape.pane, tc)!)),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  children: [
                    // the chip's face, gone in the first quarter
                    if (tc < 0.3)
                      Opacity(
                        opacity: (1 - tc / 0.25).clamp(0.0, 1.0),
                        child: Center(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            spacing: 6,
                            children: [
                              Icon(alerting ? Icons.error_outline : Icons.auto_awesome, size: 18, color: alerting ? LivePalette.emberDeep : LivePalette.onSeaContainer),
                              Flexible(child: Text(alerting ? state.alertChip : 'Look into it', overflow: TextOverflow.clip, softWrap: false, style: GoogleFonts.ibmPlexMono(fontSize: 11, fontWeight: FontWeight.w500, color: alerting ? LivePalette.emberDeep : LivePalette.onSeaContainer))),
                            ],
                          ),
                        ),
                      ),
                    // the sheet, laid out at its final size, fading in after a third
                    if (tc > 0.3)
                      Opacity(
                        opacity: ((tc - 0.35) / 0.65).clamp(0.0, 1.0),
                        child: OverflowBox(
                          alignment: Alignment.topLeft,
                          minWidth: target.width,
                          maxWidth: target.width,
                          minHeight: target.height,
                          maxHeight: target.height,
                          child: _Sheet(run: run),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// The sheet: who is reading, the alert, the reads with where each stands, the summary typing
/// in, the facts it cites, the runbook's actions waiting for a tap, the audit line.
class _Sheet extends StatelessWidget {
  const _Sheet({required this.run});
  final AnalystRun run;

  Widget _caption(String text) => Padding(padding: const EdgeInsets.only(top: 16, bottom: 4), child: Text(text, style: GoogleFonts.ibmPlexMono(fontSize: 11, letterSpacing: 0.9, color: LivePalette.muted)));

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    return ListenableBuilder(
      listenable: run,
      builder: (context, _) {
        final ServiceNode node = run.node;
        final (String, String)? alert = node.alerts.firstOrNull;
        final List<RunbookStep> actions = [for (final s in node.runbook) if (s.action != null && ConsoleState.actionLabels.containsKey(s.action)) s];
        final int reads = run.steps.where((s) => s.state == ReadState.done || s.state == ReadState.failed).length;
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 12, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                spacing: 12,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: const BoxDecoration(color: LivePalette.seaContainer, shape: BoxShape.circle),
                    child: const Icon(Icons.auto_awesome, size: 20, color: LivePalette.onSeaContainer),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('The analyst', style: GoogleFonts.archivo(fontSize: 16, fontWeight: FontWeight.w600, color: LivePalette.ink)),
                        Text('reads run by themselves', style: GoogleFonts.archivo(fontSize: 12, color: LivePalette.muted)),
                      ],
                    ),
                  ),
                  IconButton(tooltip: 'Close the analyst', onPressed: state.closeAnalyst, icon: const Icon(Icons.close)),
                ],
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.only(right: 8, top: 12),
                  children: [
                    Container(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                      decoration: BoxDecoration(color: alert == null ? LivePalette.quiet : LivePalette.emberContainer, borderRadius: BorderRadius.circular(EstateShape.card)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 4,
                        children: [
                          Text(alert == null ? 'ON REQUEST · ${node.name.toUpperCase()}' : alert.$1.toUpperCase(), style: GoogleFonts.archivo(fontSize: 13, fontWeight: FontWeight.w600, letterSpacing: 0.3, color: alert == null ? LivePalette.ink : LivePalette.emberDeep)),
                          Text(
                            alert == null ? '${node.namespace ?? node.group} · ${node.workload == null ? 'no workload' : '${node.workload!.kind} ${node.workload!.name}'}' : alert.$2,
                            style: GoogleFonts.archivo(fontSize: 13, height: 1.38, color: alert == null ? LivePalette.inkSoft : const Color(0xFF4A1A10)),
                          ),
                        ],
                      ),
                    ),
                    _caption('READS · RAN BY THEMSELVES'),
                    for (final s in run.steps) _StepRow(step: s),
                    const SizedBox(height: 10),
                    if (run.finished)
                      _Typed(key: ValueKey(run.summary), text: run.summary)
                    else
                      Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text('Reading…', style: GoogleFonts.archivo(fontSize: 15, color: LivePalette.muted))),
                    if (run.finished && run.steps.any((s) => s.cite != null)) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final s in run.steps)
                            if (s.cite != null)
                              ActionChip(
                                label: Text(s.cite!),
                                labelStyle: GoogleFonts.archivo(fontSize: 12, fontWeight: FontWeight.w500, color: LivePalette.ink),
                                backgroundColor: LivePalette.white,
                                side: const BorderSide(color: LivePalette.outline),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(EstateShape.control)),
                                tooltip: s == run.logStep ? 'Open the log' : 'Show it in the pane',
                                onPressed: () {
                                  state.closeAnalyst();
                                  state.select(node.id);
                                  if (s == run.logStep && run.worst != null) state.openPodLogs(run.worst!.name);
                                },
                              ),
                        ],
                      ),
                    ],
                    if (actions.isNotEmpty) ...[
                      _caption('RUNBOOK · ACTIONS WAIT FOR YOU'),
                      for (final a in actions)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            spacing: 10,
                            children: [
                              Container(
                                width: 56,
                                height: 22,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(color: LivePalette.emberContainer, borderRadius: BorderRadius.circular(EstateShape.tag)),
                                child: Text('ACTION', style: GoogleFonts.ibmPlexMono(fontSize: 10.5, color: LivePalette.emberDeep)),
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('${ConsoleState.actionLabels[a.action]} ${node.name}', style: GoogleFonts.archivo(fontSize: 13.5, fontWeight: FontWeight.w600, color: LivePalette.ink)),
                                    Text('no auto-run policy · one tap', style: GoogleFonts.archivo(fontSize: 11.5, color: LivePalette.muted)),
                                  ],
                                ),
                              ),
                              FilledButton.tonal(
                                style: FilledButton.styleFrom(backgroundColor: LivePalette.tonal, foregroundColor: LivePalette.ink, minimumSize: const Size(0, 36)),
                                onPressed: () {
                                  state.closeAnalyst();
                                  state.select(node.id);
                                  state.pickAction(a.action!);
                                },
                                child: const Text('Review'),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 8, right: 8),
                child: Text('AUDIT · $reads READ${reads == 1 ? '' : 'S'} BY THE CONSOLE · ACTIONS BY YOU', style: GoogleFonts.ibmPlexMono(fontSize: 10.5, letterSpacing: 0.6, color: LivePalette.muted)),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({required this.step});
  final AnalystStep step;

  @override
  Widget build(BuildContext context) {
    final Widget mark = switch (step.state) {
      ReadState.waiting => const Icon(Icons.radio_button_unchecked, size: 20, color: LivePalette.outline),
      ReadState.running => const SizedBox(width: 20, height: 20, child: Padding(padding: EdgeInsets.all(2), child: CircularProgressIndicator(strokeWidth: 2.2, color: LivePalette.sea))),
      ReadState.done => const Icon(Icons.check_circle, size: 20, color: LivePalette.ink),
      ReadState.failed => const Icon(Icons.error_outline, size: 20, color: LivePalette.ember),
    };
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 42),
      child: Row(
        spacing: 10,
        children: [
          AnimatedSwitcher(duration: const Duration(milliseconds: 200), child: KeyedSubtree(key: ValueKey(step.state), child: mark)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(step.title, style: GoogleFonts.archivo(fontSize: 13.5, fontWeight: FontWeight.w600, color: step.state == ReadState.waiting ? LivePalette.muted : LivePalette.ink)),
                if (step.result != null) Text(step.result!, style: GoogleFonts.ibmPlexMono(fontSize: 11.5, color: step.state == ReadState.failed ? LivePalette.emberDeep : LivePalette.inkSoft)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Text that types itself in with a running cursor; whole at once when motion is reduced.
class _Typed extends StatefulWidget {
  const _Typed({super.key, required this.text});
  final String text;

  @override
  State<_Typed> createState() => _TypedState();
}

class _TypedState extends State<_Typed> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker((e) => setState(() => _t = e.inMicroseconds / 1e6));
  double _t = 0;
  bool _reduce = false;

  static const double perSecond = 120;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduce = MediaQuery.disableAnimationsOf(context);
    if (!_reduce && !_ticker.isActive) _ticker.start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final int n = _reduce ? widget.text.length : math.min(widget.text.length, (_t * perSecond).floor());
    final bool typing = n < widget.text.length;
    // the cursor runs while typing and blinks for two seconds after, then the ticker rests
    final double after = _t - widget.text.length / perSecond;
    if (!_reduce && after > 2.2 && _ticker.isActive) _ticker.stop();
    final bool cursor = !_reduce && (typing || (after < 2.2 && (after * 2).floor().isEven));
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: widget.text.substring(0, n)),
          if (cursor) const WidgetSpan(alignment: PlaceholderAlignment.middle, child: SizedBox(width: 2, height: 18, child: ColoredBox(color: LivePalette.sea))),
        ],
      ),
      style: GoogleFonts.archivo(fontSize: 15, height: 1.48, color: LivePalette.ink),
    );
  }
}
