import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../console_state.dart';
import '../live/palette.dart';
import '../model/deploys.dart';
import '../model/estate_data.dart';
import '../work/work_widgets.dart';
import 'browser.dart' as browser;
import 'visit_link.dart';

/// Where a step points: the map, the pane beside it (a service's sheet), the briefing, the
/// visitor's chip, or nothing (the words over the dimmed page).
enum TourAnchor { map, pane, briefing, chip, none }

/// One step of the visitor's guided tour (the contract Quantlay and Axis Learning keep: `demo=tour`,
/// `from`, `return`, `step`; Next/Back/Leave; ←/→/Esc; the last step sends the visitor back).
class TourStep {
  const TourStep({required this.id, required this.chapter, required this.title, required this.body, required this.anchor, required this.enter, this.tryIt});
  final String id;

  /// The step's chapter, set before the count ("THE ESTATE · 1 OF 6").
  final String chapter;
  final String title;
  final String Function(ConsoleState state) body;

  /// One thing to try while the step is up, under the words.
  final String? tryIt;
  final TourAnchor anchor;

  /// What the page does when the step arrives.
  final void Function(ConsoleState state) enter;
}

int _visibleNamespaces() => {for (final n in EstateData.nodes) if (n.workload != null) n.workload!.namespace}.length;

final List<TourStep> tourSteps = [
  TourStep(
    id: 'estate',
    chapter: 'The estate',
    title: 'This is my estate, live',
    body: (s) => 'Three NVIDIA DGX Sparks run one k3s cluster. Each box is a namespace, each dot a workload; '
        'the readings on them are measured every tick, not drawn.',
    tryIt: 'Pinch or scroll to zoom; tap a box to open it.',
    anchor: TourAnchor.map,
    enter: (s) {
      s.briefing = false;
      s.nodePane = false;
      s.showAs = ShowAs.map; // a phone visitor opens on the list: the step is about the map
    },
  ),
  TourStep(
    id: 'service',
    chapter: 'A service',
    title: 'Any service, opened',
    body: (s) => 'Its pods, revisions, volumes and conditions: states and counts. '
        'What you will not find here, for any service: a log, a secret, an environment value, an address.',
    tryIt: 'Tap another service on the map.',
    anchor: TourAnchor.pane,
    enter: (s) => s.tourSelect(s.tourService),
  ),
  TourStep(
    id: 'since',
    chapter: 'Lately',
    title: 'What the estate has been doing',
    body: (s) => 'The console opens on this every morning: what changed and who changed it (the pipeline or a hand), '
        'and what needs attention.',
    anchor: TourAnchor.briefing,
    enter: (s) => s.briefing = true,
  ),
  TourStep(
    id: 'deploy',
    chapter: 'A deploy',
    title: 'A deploy, replayed',
    body: (s) => 'This is how every change reaches the cluster, replayed on a real workload: '
        'nothing is built by hand, nothing is applied by hand.',
    tryIt: 'Watch its halo move on the map.',
    anchor: TourAnchor.map,
    enter: (s) {
      s.briefing = false;
      s.nodePane = false;
      s.showAs = ShowAs.map; // the halo moves on the map
      s.startReplay();
    },
  ),
  TourStep(
    id: 'rbac',
    chapter: 'What you cannot see',
    title: 'Read-only, by the API server',
    body: (s) => 'You are reading as estate-visitor. Kubernetes RBAC binds that account namespace by namespace '
        '(${_visibleNamespaces()} with workloads on this map) and in none of the private ones: the API server refuses '
        'those reads; this page does not hide them. No Secrets, ConfigMaps or logs anywhere, and nothing you do here changes anything.',
    anchor: TourAnchor.chip,
    enter: (s) => s.briefing = false,
  ),
  TourStep(
    id: 'end',
    chapter: 'The end',
    title: 'That is the estate',
    body: (s) => 'Keep exploring: open any box or service. Everything here is live and read-only.',
    anchor: TourAnchor.none,
    enter: (s) => s.briefing = false,
  ),
];

/// The tour's colours on the dim (the way Quantlay's and Axis Learning's tours set their words): the
/// page dims in ink, the words stand on it in paper, the count and the marks in a light ember.
abstract final class TourInk {
  static const Color scrim = Color(0xD12A2825); // ink at .82
  static const Color shade = Color(0xC72A2825); // ink at .78, deeper under the words
  static const Color ink = LivePalette.paper;
  static const Color quiet = Color(0xC7FBFAF7); // paper at .78
  static const Color accent = Color(0xFFF5B3A3); // a light ember, 4.5:1 on the dim
  static const Color ring = Color(0xE6FBFAF7);
  static const double ringWidth = 2, radius = 24, inset = 8, measure = 440;
}

/// The tour over the visitor's page: the page dimmed except the part the step points at (lit,
/// ringed, and live to touch), and the step's words set on the dim beside it, with a deeper shade
/// under them; on a phone the words stand at the foot (or the head, when the lit part is low) and
/// the light stays clear of them. ←/→/Esc move through it.
class TourLayer extends StatefulWidget {
  const TourLayer({super.key, required this.rects});

  /// Where each anchor sits in this layer.
  final Map<TourAnchor, Rect> rects;

  @override
  State<TourLayer> createState() => _TourLayerState();
}

class _TourLayerState extends State<TourLayer> {
  final GlobalKey _words = GlobalKey(debugLabel: 'tour words');
  Size? _measured;

  void _measure() {
    final RenderBox? box = _words.currentContext?.findRenderObject() as RenderBox?;
    if (!mounted || box == null || !box.hasSize) return;
    if (_measured != box.size) setState(() => _measured = box.size);
  }

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final int? at = state.tourStep;
    if (at == null) return const SizedBox.shrink();
    final TourStep step = tourSteps[at];
    final bool reduce = MediaQuery.disableAnimationsOf(context);
    final EdgeInsets safe = MediaQuery.paddingOf(context);
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    return LayoutBuilder(builder: (context, c) {
      final Size size = c.biggest;
      final bool compact = size.width < 600;
      final double measure = TourInk.measure < size.width - 40 ? TourInk.measure : size.width - 40;
      final Size text = _measured ?? Size(measure, compact ? 320 : 280);
      Rect? hole = widget.rects[step.anchor]?.inflate(TourInk.inset).intersect(Offset.zero & size);
      if (hole != null && (hole.width <= 0 || hole.height <= 0)) hole = null;
      double? left, right, top, bottom, width;
      if (compact) {
        const double edge = 20;
        left = edge;
        right = edge;
        // at the head only for a part that sits low (a service's sheet); else at the foot, the light above
        if (hole != null && hole.center.dy > size.height * .55) {
          top = safe.top + edge;
          final double floor = top + text.height + 16;
          if (hole.top < floor) hole = Rect.fromLTRB(hole.left, floor < hole.bottom - 48 ? floor : hole.bottom - 48, hole.right, hole.bottom);
        } else {
          bottom = safe.bottom + edge;
          final double ceiling = size.height - bottom - text.height - 16;
          if (hole != null && hole.bottom > ceiling) hole = Rect.fromLTRB(hole.left, hole.top, hole.right, ceiling > hole.top + 48 ? ceiling : hole.top + 48);
        }
      } else if (hole == null) {
        width = size.width - 64 < 560 ? size.width - 64 : 560;
        left = (size.width - width) / 2;
        top = ((size.height - text.height) / 2).clamp(safe.top + 96, size.height);
      } else {
        const double edge = 32;
        final double roomLeft = hole.left - edge * 2, roomRight = size.width - hole.right - edge * 2;
        final double room = roomLeft > roomRight ? roomLeft : roomRight;
        final double below = size.height - hole.bottom - edge - safe.bottom, above = hole.top - edge - safe.top;
        if (room >= 300) {
          // beside the lit part, as wide as the room allows (up to the measure)
          width = room < measure ? room : measure;
          left = roomRight >= roomLeft ? hole.right + edge : hole.left - edge - width;
          top = hole.top.clamp(safe.top + 24, (size.height - text.height - 24).clamp(safe.top + 24, size.height));
        } else if (below >= text.height + 24 || above >= text.height + 24) {
          width = measure;
          left = hole.left.clamp(edge, (size.width - measure - edge).clamp(edge, size.width));
          top = below >= above ? hole.bottom + edge : hole.top - edge - text.height;
        } else {
          // the lit part fills the page (the map, the briefing): the words at the foot, the light above them
          width = measure;
          left = (hole.left + edge).clamp(edge, (size.width - measure - edge).clamp(edge, size.width));
          bottom = safe.bottom + edge;
          final double ceiling = size.height - bottom - text.height - 24;
          if (hole.bottom > ceiling) hole = Rect.fromLTRB(hole.left, hole.top, hole.right, ceiling > hole.top + 48 ? ceiling : hole.top + 48);
        }
      }
      final double wordsTop = top ?? (size.height - (bottom ?? 0) - text.height);
      final Rect area = Rect.fromLTWH(left, wordsTop, width ?? (size.width - left - (right ?? 0)), text.height);
      final Duration d = reduce ? Duration.zero : const Duration(milliseconds: 420);
      return Focus(
        autofocus: true,
        onKeyEvent: (node, e) {
          if (e is! KeyDownEvent) return KeyEventResult.ignored;
          if (e.logicalKey == LogicalKeyboardKey.arrowRight) {
            at + 1 < tourSteps.length ? state.tourNext() : state.endTour();
          } else if (e.logicalKey == LogicalKeyboardKey.arrowLeft) {
            state.tourBack();
          } else if (e.logicalKey == LogicalKeyboardKey.escape) {
            state.endTour();
          } else {
            return KeyEventResult.ignored;
          }
          return KeyEventResult.handled;
        },
        child: BlockSemantics(
          child: Stack(
            children: [
              // the dim, the shade under the words, the ring; the lit part stays live to touch
              Positioned.fill(
                child: IgnorePointer(
                  child: TweenAnimationBuilder<Rect?>(
                    tween: RectTween(end: hole ?? Rect.fromCenter(center: size.center(Offset.zero), width: 0, height: 0)),
                    duration: d,
                    curve: Easing.emphasizedDecelerate,
                    builder: (context, r, _) => CustomPaint(painter: _Spot(hole: r, words: area, foot: bottom != null, head: compact && top != null)),
                  ),
                ),
              ),
              for (final r in _around(hole, size)) Positioned.fromRect(rect: r, child: const ModalBarrier(dismissible: false, color: Colors.transparent)),
              Positioned(
                left: left,
                right: right,
                top: top,
                bottom: bottom,
                width: width,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: size.height * .62),
                  child: KeyedSubtree(
                    key: _words,
                    child: AnimatedSwitcher(
                      duration: reduce ? Duration.zero : const Duration(milliseconds: 220),
                      child: _Words(key: ValueKey('tour-step-${step.id}'), step: step, at: at, compact: compact),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    });
  }

  /// The four strips around the hole (or the whole page) that take touches.
  static List<Rect> _around(Rect? hole, Size size) {
    if (hole == null) return [Offset.zero & size];
    final Rect h = hole.intersect(Offset.zero & size);
    return [
      Rect.fromLTRB(0, 0, size.width, h.top),
      Rect.fromLTRB(0, h.bottom, size.width, size.height),
      Rect.fromLTRB(0, h.top, h.left, h.bottom),
      Rect.fromLTRB(h.right, h.top, size.width, h.bottom),
    ].where((r) => r.width > 0 && r.height > 0).toList();
  }
}

/// The dim with the lit part cut out and ringed, and the deeper shade under the words: on a phone a
/// band rising from the foot (or falling from the head), on a wide page an edgeless shadow around
/// them. The shade never reaches into the light.
class _Spot extends CustomPainter {
  const _Spot({required this.hole, required this.words, this.foot = false, this.head = false});
  final Rect? hole;
  final Rect words;
  final bool foot, head;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect all = Offset.zero & size;
    final RRect? lit = hole == null || hole!.isEmpty ? null : RRect.fromRectAndRadius(hole!, const Radius.circular(TourInk.radius));
    final Path outside = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(all);
    if (lit != null) outside.addRRect(lit);
    canvas.drawPath(outside, Paint()..color = TourInk.scrim);
    canvas.save();
    canvas.clipPath(outside);
    const double fade = 56;
    if (foot || head) {
      final Rect band = foot ? Rect.fromLTRB(0, words.top - fade, size.width, size.height) : Rect.fromLTRB(0, 0, size.width, words.bottom + fade);
      final double reach = fade / (band.height > fade ? band.height : fade);
      canvas.drawRect(
        band,
        Paint()
          ..shader = LinearGradient(
            begin: foot ? Alignment.topCenter : Alignment.bottomCenter,
            end: foot ? Alignment.bottomCenter : Alignment.topCenter,
            colors: [TourInk.shade.withValues(alpha: 0), TourInk.shade],
            stops: [0, reach],
          ).createShader(band),
      );
    } else {
      canvas.drawRRect(
        RRect.fromRectAndRadius(words.inflate(20), const Radius.circular(32)),
        Paint()
          ..color = TourInk.shade
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 28),
      );
    }
    canvas.restore();
    if (lit == null) return;
    canvas.drawRRect(
      lit,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = TourInk.ringWidth
        ..color = TourInk.ring,
    );
  }

  @override
  bool shouldRepaint(_Spot old) => old.hole != hole || old.words != words || old.foot != foot || old.head != head;
}

/// The step's words, set on the dim: the tour's marks (done, this one, to come), the chapter and the
/// count, the title in the console's editorial face, the reading, one thing to try, and Next, Back
/// and Leave (on the last step, back to where the visitor came from, or keep exploring).
class _Words extends StatelessWidget {
  const _Words({super.key, required this.step, required this.at, required this.compact});
  final TourStep step;
  final int at;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final int n = tourSteps.length;
    final bool last = at == n - 1;
    final TourEntry? entry = state.tourEntry;
    final Uri? back = entry?.back;
    final ButtonStyle next = FilledButton.styleFrom(
      backgroundColor: TourInk.ink,
      foregroundColor: LivePalette.ink,
      minimumSize: const Size(0, 48),
      padding: const EdgeInsets.symmetric(horizontal: 20),
      shape: const StadiumBorder(),
      textStyle: workSans(15, weight: FontWeight.w600),
    );
    final ButtonStyle plain = TextButton.styleFrom(foregroundColor: TourInk.ink, minimumSize: const Size(0, 48), textStyle: workSans(15, weight: FontWeight.w500));
    return Semantics(
      liveRegion: true,
      label: 'Tour, step ${at + 1} of $n: ${step.title}',
      // the words scroll when they are taller than their room; the buttons stay in view under them
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: SingleChildScrollView(
              child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(children: [
              for (int i = 0; i < n; i++)
                Container(
                  width: compact ? 14 : 18,
                  height: 3,
                  margin: const EdgeInsets.only(right: 4),
                  decoration: BoxDecoration(
                    color: i == at ? TourInk.accent : TourInk.ink.withValues(alpha: i < at ? .5 : .2),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
            ]),
            const SizedBox(height: 12),
            Text('${step.chapter.toUpperCase()} · ${at + 1} OF $n', style: workMono(12, color: TourInk.accent, weight: FontWeight.w500, spacing: 1.2)),
            const SizedBox(height: 6),
            Semantics(header: true, child: Text(step.title, style: workSerif(compact ? 30 : 36, height: 1.15, color: TourInk.ink))),
            const SizedBox(height: 10),
            Text(step.body(state), style: workSans(compact ? 15 : 16, color: TourInk.ink, height: 1.5)),
            if (step.tryIt != null) ...[
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  const Padding(padding: EdgeInsets.only(top: 1), child: Icon(Icons.touch_app_outlined, size: 18, color: TourInk.accent)),
                  Expanded(child: Text(step.tryIt!, style: workSans(14, color: TourInk.quiet, height: 1.4))),
                ],
              ),
            ],
            if (step.id == 'deploy') ...[const SizedBox(height: 14), ReplayStages(compact: compact)],
          ],
              ),
            ),
          ),
          const SizedBox(height: 18),
            if (!last)
              Row(
                spacing: 4,
                children: [
                  FilledButton.icon(
                    key: const ValueKey('tour-next'),
                    style: next,
                    onPressed: state.tourNext,
                    icon: const Icon(Icons.arrow_forward, size: 18),
                    iconAlignment: IconAlignment.end,
                    label: const Text('Next'),
                  ),
                  if (at > 0) TextButton(key: const ValueKey('tour-back'), style: plain, onPressed: state.tourBack, child: const Text('Back')),
                  const Spacer(),
                  TextButton.icon(
                    key: const ValueKey('tour-leave'),
                    style: TextButton.styleFrom(foregroundColor: TourInk.quiet, minimumSize: const Size(0, 48)),
                    onPressed: state.endTour,
                    icon: const Icon(Icons.close, size: 18),
                    label: const Text('Leave'),
                  ),
                ],
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (back != null) ...[
                    FilledButton.icon(
                      key: const ValueKey('tour-back-home'),
                      style: next,
                      onPressed: () => browser.leave(back),
                      icon: const Icon(Icons.arrow_back, size: 18),
                      label: Text('Back to ${entry?.fromWords ?? 'where you were'}'),
                    ),
                    TextButton(style: plain, onPressed: state.endTour, child: const Text('Keep exploring')),
                  ] else
                    FilledButton(style: next, onPressed: state.endTour, child: const Text('Keep exploring')),
                  TextButton(key: const ValueKey('tour-back'), style: plain, onPressed: state.tourBack, child: const Text('Back')),
                ],
              ),
        ],
      ),
    );
  }
}

/// The replay's stages, the current one lit, on the dim: the path every change takes to the
/// cluster. It says it is a replay; nothing deploys from here.
class ReplayStages extends StatelessWidget {
  const ReplayStages({super.key, this.compact = false});

  /// A phone: the stage it is at, with marks for the six; not all six spelled out.
  final bool compact;

  static const List<(DeployPhase, String)> stages = [
    (DeployPhase.queued, 'A change merges; its workflow queues on the cluster’s own runners (ARC).'),
    (DeployPhase.building, 'buildkitd builds the image on the cluster.'),
    (DeployPhase.promoting, 'CI pins the new digest in quantlay-infra: a commit, never a tag.'),
    (DeployPhase.reconciling, 'Flux sees the commit and applies it.'),
    (DeployPhase.rolling, 'Kubernetes rolls the pods: new ones Ready before old ones go.'),
    (DeployPhase.done, 'Deployed. The console followed it the whole way.'),
  ];

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final DeployWatch? w = state.replay;
    final int now = w == null ? -1 : stages.indexWhere((s) => s.$1 == w.phase);
    if (compact) {
      final (DeployPhase, String)? at = now < 0 ? null : stages[now];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Row(spacing: 10, children: [
            if (w != null) Flexible(child: Text('${w.target.namespace}/${w.target.workload}', maxLines: 1, overflow: TextOverflow.ellipsis, style: workMono(12, color: TourInk.ink, weight: FontWeight.w500))),
            Text('REPLAY · NOTHING DEPLOYS', style: workMono(10.5, color: TourInk.quiet, weight: FontWeight.w500, spacing: 0.6)),
          ]),
          Row(spacing: 4, children: [
            for (int i = 0; i < stages.length; i++)
              Expanded(child: Container(height: 3, decoration: BoxDecoration(color: i <= now ? (i == now ? TourInk.accent : TourInk.ink) : TourInk.ink.withValues(alpha: .2), borderRadius: BorderRadius.circular(2)))),
          ]),
          if (at != null)
            Text.rich(TextSpan(children: [
              TextSpan(text: '${at.$1.label}  ', style: workMono(12, color: TourInk.accent, weight: FontWeight.w500)),
              TextSpan(text: at.$2, style: workSans(14, color: TourInk.ink, height: 1.4)),
            ])),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 7,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (w != null) Text('${w.target.namespace}/${w.target.workload}', style: workMono(12, color: TourInk.ink, weight: FontWeight.w500)),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(border: Border.all(color: TourInk.quiet), borderRadius: BorderRadius.circular(10)),
              child: Text('REPLAY · NOTHING DEPLOYS', style: workMono(10.5, color: TourInk.quiet, weight: FontWeight.w500, spacing: 0.6)),
            ),
          ],
        ),
        for (final (i, (phase, words)) in stages.indexed)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: i < now || (i == now && phase == DeployPhase.done)
                    ? const Icon(Icons.check_circle, size: 14, color: TourInk.ink)
                    : i == now
                        ? const PulseDot(size: 10, color: TourInk.accent)
                        : Icon(Icons.radio_button_unchecked, size: 14, color: TourInk.ink.withValues(alpha: .35)),
              ),
              SizedBox(width: 82, child: Text(phase.label, style: workMono(11.5, color: i <= now ? TourInk.ink : TourInk.quiet, weight: i == now ? FontWeight.w500 : FontWeight.w400))),
              Expanded(child: Text(words, style: workSans(13, color: i <= now ? TourInk.ink : TourInk.quiet, height: 1.35))),
            ],
          ),
      ],
    );
  }
}
