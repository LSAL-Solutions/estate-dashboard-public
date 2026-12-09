import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/estate_theme.dart';
import '../console_state.dart';
import '../frame/live_frame.dart';
import '../live/geometry.dart';
import '../live/glyph.dart';
import '../live/motion.dart';
import '../live/palette.dart';
import '../live/zoomable_board.dart';
import '../model/deploys.dart';
import '../model/estate_data.dart';
import '../model/live_estate.dart';

/// The Delivery destination: every change arrives as a front. The newest deploy rides a ribbon
/// from the merge through the runner, the build, the registry, the promote commit and Flux into
/// its namespace, where the new pod morphs in, the old one fades, and the ribbon fades once the
/// rollout is Ready. A rollout under way right now takes over the drawing; otherwise the last one
/// replays, and the scrubber walks it. The runs, Flux and the open pull requests sit beside it.
class DeliveryLive extends StatelessWidget {
  const DeliveryLive({super.key, required this.supportingWidth});
  final double supportingWidth;

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    return TwoPanes(primary: const _Front(), supporting: const _DeliveryPane(), supportingWidth: supportingWidth, open: state.paneOpen);
  }
}

/// The deploy this view draws: one CI run, where it lands, the deploy the console follows for it
/// (when it is live), and its jobs and steps as last read.
class DeployStory {
  DeployStory({required this.run, required this.target, this.watch, this.jobs});

  final CiRun run;

  /// Where it lands; null for a pipeline that deploys nothing (a pull request's checks).
  final DeployTarget? target;
  final DeployWatch? watch;
  final List<RunJob>? jobs;

  String get env => target?.env ?? 'checks';
  String get namespace => target?.namespace ?? '';
  String get workload => target?.workload ?? '';
  Kustomization? get kustomization => target?.flux(EstateData.current);
  PlatformService? get service => target?.service(EstateData.current);

  /// Moving now: the console follows it, or its run is still in flight.
  bool get live => watch?.active ?? run.inFlight;

  static DeployStory of(CiRun run, ConsoleState state) =>
      DeployStory(run: run, target: DeployTarget.of(run), watch: state.deploys[run.key], jobs: state.runJobs[run.key]);

  String get digest {
    final String? image = service?.image;
    if (image == null) return 'digest';
    final int at = image.indexOf('@sha256:');
    return at < 0 ? image.split('/').last : '${image.split('/').last.split('@').first}@${image.substring(at + 8, math.min(image.length, at + 15))}';
  }

  /// Each stage's state, left to right: `done`, `live`, `wait`, `failed` or `skipped`. CI stages
  /// come from the run's steps (each step belongs to a stage by its name); the registry follows
  /// the image's build; Flux and the rollout from the deploy being followed. Null when nothing
  /// says more than the run's own status (no steps read, not followed).
  List<String>? stageStates() {
    final List<RunJob>? js = jobs;
    final List<String> out = List.filled(DeployStage.values.length, 'wait');
    if (js == null || js.isEmpty) {
      if (watch == null) return null;
    } else {
      for (final stage in [DeployStage.merge, DeployStage.runner, DeployStage.build, DeployStage.promote]) {
        final List<RunStep> steps = [for (final j in js) if (!j.skipped) for (final st in j.steps) if (st.stage == stage && !st.skipped) st];
        final bool queuedJob = stage == DeployStage.runner && js.any((j) => j.status == 'queued' || j.status == 'waiting');
        out[stage.index] = steps.any((x) => x.bad)
            ? 'failed'
            : queuedJob || steps.any((x) => x.running)
                ? 'live'
                : steps.isEmpty
                    ? (run.inFlight ? 'wait' : 'skipped')
                    : steps.every((x) => x.done)
                        ? 'done'
                        : steps.any((x) => x.done)
                            ? 'live'
                            : 'wait';
      }
      final String build = out[DeployStage.build.index];
      out[DeployStage.registry.index] = build == 'done' ? 'done' : build == 'skipped' ? 'skipped' : build == 'failed' ? 'wait' : 'wait';
    }
    final DeployPhase? phase = watch?.phase;
    if (target == null) {
      out[DeployStage.reconcile.index] = 'skipped';
      out[DeployStage.rollout.index] = 'skipped';
    } else if (phase != null) {
      out[DeployStage.reconcile.index] = switch (phase) {
        DeployPhase.reconciling => 'live',
        DeployPhase.rolling || DeployPhase.done => 'done',
        _ => 'wait',
      };
      out[DeployStage.rollout.index] = switch (phase) {
        DeployPhase.rolling => 'live',
        DeployPhase.done => 'done',
        _ => 'wait',
      };
      if (phase == DeployPhase.promoting && out[DeployStage.promote.index] == 'done') out[DeployStage.reconcile.index] = 'live';
    } else if (!run.inFlight && !run.bad) {
      // a past deploy that passed: Flux applied it and it rolled
      out[DeployStage.reconcile.index] = 'done';
      out[DeployStage.rollout.index] = 'done';
    }
    if (run.bad && !out.contains('failed')) {
      final int first = out.indexWhere((x) => x != 'done' && x != 'skipped');
      if (first >= 0) out[first] = 'failed';
    }
    return out;
  }
}

class _Front extends StatefulWidget {
  const _Front();

  @override
  State<_Front> createState() => _FrontState();
}

/// When each stage of a deploy begins, as a fraction of the replay (merge, runner, build,
/// registry, promote, reconcile, rollout); the rollout turns Ready at [_readyAt].
const List<double> _stageAt = [0.0, 0.07, 0.16, 0.30, 0.40, 0.50, 0.62];
const double _readyAt = 0.9;
const List<(double, String)> _phases = [(0.0, 'MERGE'), (0.16, 'BUILD'), (0.30, 'REGISTRY'), (0.40, 'PROMOTE'), (0.50, 'RECONCILE'), (0.62, 'ROLLOUT'), (_readyAt, 'READY')];

/// Where the drawing stands for stage states read live: the first stage not finished, a little
/// way in; Ready when all are.
double _uOf(List<String> states) {
  final int at = states.indexWhere((x) => x != 'done' && x != 'skipped');
  if (at < 0) return 0.95;
  if (at == DeployStage.rollout.index && states[at] == 'live') return 0.75;
  return _stageAt[at] + (states[at] == 'live' ? 0.04 : 0.0);
}

class _FrontState extends State<_Front> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);

  /// The clock the motion runs on; it runs on while a replay holds, so springs settle.
  final ValueNotifier<double> _t = ValueNotifier(0);
  final SpringBag _springs = SpringBag();
  double _start = 0, _last = 0, _dt = 0;
  bool _paused = false;
  double _pos = 0;
  bool _reduce = false;

  /// The stage whose logs are open under the drawing.
  DeployStage? _stage;

  /// The run the replay was started for (a new choice replays from the start).
  String? _replayFor;
  Timer? _poll;

  /// A replay plays once over this many seconds, then rests at its end.
  static const double period = 14;

  void _tick(Duration elapsed) {
    final double s = elapsed.inMicroseconds / 1e6;
    _dt = math.min(0.1, math.max(0.0, s - _last));
    _last = s;
    _t.value = s;
  }

  @override
  void initState() {
    super.initState();
    // the shown run's jobs and steps: every 4 s while it moves, once for a past one
    _poll = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!mounted) return;
      final ConsoleState state = ConsoleScope2.of(context);
      final CiRun? run = _shown(state);
      if (run != null && (run.inFlight || (state.deploys[run.key]?.active ?? false) || !state.runJobs.containsKey(run.key))) state.loadRunJobs(run);
    });
  }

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
    _poll?.cancel();
    _ticker.dispose();
    _t.dispose();
    super.dispose();
  }

  /// The run on show: the one chosen, else the newest deploy under way; null = quiet.
  static CiRun? _shown(ConsoleState state) {
    final String? key = state.deliveryRun;
    if (key != null) return EstateData.ci.where((r) => r.key == key).firstOrNull ?? state.deploys[key]?.run;
    return state.activeDeploys.firstOrNull?.run;
  }

  /// Where a replay ends: Ready, or the stage it failed at.
  double _end(DeployStory story) {
    if (!story.run.bad) return 0.95;
    final int failed = story.stageStates()?.indexOf('failed') ?? -1;
    return failed >= 0 ? _stageAt[failed] + 0.03 : 0.2;
  }

  /// The replay's position: played once from its start, resting at its end; or where the
  /// scrubber left it.
  double _replayU(DeployStory story) {
    if (_paused) return _pos;
    if (_reduce) return _end(story);
    return math.min(_end(story), math.max(0, (_last - _start) / period));
  }

  void _replay(DeployStory story) => setState(() {
        _paused = false;
        _start = _last;
      });

  void _scrub(double v) => setState(() {
        _paused = true;
        _pos = v;
      });

  void _open(DeployStage stage) => setState(() => _stage = _stage == stage ? null : stage);

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final CiRun? run = _shown(state);
    if (run == null) return const _Quiet();
    final DeployStory story = DeployStory.of(run, state);
    final bool live = story.live;
    if (_replayFor != run.key) {
      // a newly chosen run: its replay starts from the beginning, its logs closed
      _replayFor = run.key;
      _start = _last;
      _paused = false;
      _stage = null;
    }
    final List<String>? states = story.stageStates();
    final DeployWatch? w = story.watch;
    final String where = story.target == null ? 'checks only' : 'into ${story.target!.namespace}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 18, 24, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            spacing: 12,
            children: [
              if (state.deliveryRun != null)
                IconButton(tooltip: live ? 'Back to the deploys' : 'Back to the past deploys', onPressed: state.clearDeliveryRun, icon: const Icon(Icons.arrow_back)),
              Flexible(
                child: Text(
                  '${live ? 'Now' : 'Replay'} · ${run.name} ${run.sha7} $where',
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.archivo(fontSize: 16, fontWeight: FontWeight.w600, color: LivePalette.ink),
                ),
              ),
              Container(
                height: 24,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: run.bad ? LivePalette.emberContainer : live ? LivePalette.seaContainer : LivePalette.quiet, borderRadius: BorderRadius.circular(EstateShape.tag)),
                child: Text(
                  '${run.at == null ? '' : '${clockWords(run.at)} · '}${(live ? (w?.phase.label ?? 'in flight') : run.outcome).toUpperCase()}',
                  style: GoogleFonts.ibmPlexMono(fontSize: 11, color: run.bad ? LivePalette.emberDeep : live ? LivePalette.onSeaContainer : LivePalette.ink),
                ),
              ),
              const Spacer(),
              if (run.url != null) TextButton(onPressed: () => state.openUrl(run.url, what: 'run ${run.sha7}'), child: const Text('GitHub ↗')),
              if (!state.paneOpen) const PaneButton(),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            flex: 5,
            child: LayoutBuilder(builder: (context, c) {
              // the board is 1000 across and as tall as the room's shape asks; the zoom is the
              // Estate map's
              final Size room = ZoomableBoard.room(context, c);
              final Size board = Size(1000, (1000 * room.height / math.max(1, room.width)).clamp(_stage == null ? 520.0 : 300.0, 760.0));
              return ZoomableBoard(
                board: board,
                child: Stack(
                  children: [
                    ValueListenableBuilder<double>(
                      valueListenable: _t,
                      builder: (context, t, _) => CustomPaint(
                        size: board,
                        painter: _FrontPainter(
                          story: story,
                          u: live && states != null ? _uOf(states) : _replayU(story),
                          states: live ? states : null,
                          failedAt: !live && run.bad ? states?.indexOf('failed') : null,
                          selected: _stage?.index,
                          t: _reduce ? 3 : t,
                          dt: _dt,
                          springs: _springs,
                          reduce: _reduce,
                        ),
                      ),
                    ),
                    // each stage opens its logs
                    for (final stage in DeployStage.values)
                      Positioned(
                        left: _FrontPainter.x0 + _FrontPainter.dx * stage.index - 48,
                        top: _FrontPainter.ty - 32,
                        width: 96,
                        height: 118,
                        child: Tooltip(
                          message: 'Logs for ${stage.label.toLowerCase()}',
                          child: Material(
                            type: MaterialType.transparency,
                            child: InkWell(
                              key: ValueKey('stage:${stage.name}'),
                              borderRadius: BorderRadius.circular(EstateShape.card),
                              onTap: () => _open(stage),
                              child: const SizedBox.expand(),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            }),
          ),
          if (_stage != null) ...[
            const SizedBox(height: 8),
            Expanded(flex: 4, child: _StageLogs(key: ValueKey('${run.key}:${_stage!.name}'), story: story, stage: _stage!, onClose: () => setState(() => _stage = null))),
          ],
          const SizedBox(height: 8),
          if (live) _LiveStrip(story: story) else _ReplayBar(u: _replayU(story), playing: !_paused && _replayU(story) < _end(story), onPlay: () => _replay(story), onScrub: _scrub, t: _t),
        ],
      ),
    );
  }
}

/// Under a live deploy: what it is doing now and how long it has been at it; no scrubber.
class _LiveStrip extends StatelessWidget {
  const _LiveStrip({required this.story});
  final DeployStory story;

  @override
  Widget build(BuildContext context) {
    final DeployWatch? w = story.watch;
    final RunStep? step = [for (final j in story.jobs ?? const <RunJob>[]) for (final s in j.steps) if (s.running) s].firstOrNull;
    final DateTime? since = DateTime.tryParse(story.run.startedAt ?? story.run.createdAt ?? '') ?? w?.seenAt;
    final Duration took = since == null ? Duration.zero : DateTime.now().toUtc().difference(since.toUtc());
    String clock(Duration d) => d.inMinutes > 0 ? '${d.inMinutes}m ${(d.inSeconds % 60).toString().padLeft(2, '0')}s' : '${d.inSeconds}s';
    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(color: LivePalette.seaContainer, borderRadius: BorderRadius.circular(EstateShape.card)),
      child: Row(
        spacing: 12,
        children: [
          const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2, color: LivePalette.onSeaContainer)),
          Expanded(
            child: Text(
              [
                'LIVE · ${(w?.phase.label ?? 'in flight').toUpperCase()}',
                if (step != null) step.name,
                clock(took),
              ].join(' · '),
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.ibmPlexMono(fontSize: 12, color: LivePalette.onSeaContainer),
            ),
          ),
          Text('steps every 4 s · tap a stage for its logs', style: GoogleFonts.archivo(fontSize: 12, color: LivePalette.onSeaContainer)),
        ],
      ),
    );
  }
}

/// Under a past deploy: play it once more, or scrub to a stage.
class _ReplayBar extends StatelessWidget {
  const _ReplayBar({required this.u, required this.playing, required this.onPlay, required this.onScrub, required this.t});
  final double u;
  final bool playing;
  final VoidCallback onPlay;
  final ValueChanged<double> onScrub;
  final ValueNotifier<double> t;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 92,
      padding: const EdgeInsets.fromLTRB(14, 10, 18, 10),
      decoration: BoxDecoration(color: LivePalette.low, borderRadius: BorderRadius.circular(EstateShape.card)),
      child: Row(
        spacing: 16,
        children: [
          FloatingActionButton(
            heroTag: 'replay',
            elevation: 1,
            backgroundColor: LivePalette.sea,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(EstateShape.card)),
            tooltip: 'Play the deploy again',
            onPressed: onPlay,
            child: const Icon(Icons.replay),
          ),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ValueListenableBuilder<double>(
                  valueListenable: t,
                  builder: (context, _, _) => Slider(value: u.clamp(0.0, 1.0), activeColor: LivePalette.sea, inactiveColor: LivePalette.hair, label: 'Scrub the replay', onChanged: onScrub),
                ),
                SizedBox(
                  height: 18,
                  child: LayoutBuilder(
                    builder: (context, c) => Stack(
                      clipBehavior: Clip.none,
                      children: [
                        for (final (f, label) in _phases)
                          Positioned(
                            left: 24 + f * (c.maxWidth - 48),
                            top: 0,
                            child: FractionalTranslation(
                              translation: Offset(f == 0 ? -0.15 : -0.5, 0),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(EstateShape.tag),
                                onTap: () => onScrub(f + 0.01),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                  child: Text(label, style: GoogleFonts.ibmPlexMono(fontSize: 10.5, letterSpacing: 0.6, color: LivePalette.muted)),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FrontPainter extends CustomPainter {
  _FrontPainter({required this.story, required this.u, required this.t, required this.dt, required this.springs, required this.reduce, this.states, this.failedAt, this.selected});
  final DeployStory story;
  final double u;
  final double t;
  final double dt;
  final SpringBag springs;
  final bool reduce;

  /// The stages' states as read live; null = from [u] (a replay).
  final List<String>? states;

  /// The stage a past deploy failed at (drawn in the error role).
  final int? failedAt;

  /// The stage whose logs are open.
  final int? selected;

  /// The track: its first stage's centre, the pitch between stages, its height.
  static const double x0 = 110, dx = 130, ty = 56;

  static const List<(GlyphKind, String)> _stages = [
    (GlyphKind.run, 'Merge'),
    (GlyphKind.builder, 'Runner'),
    (GlyphKind.builder, 'Build'),
    (GlyphKind.registry, 'Registry'),
    (GlyphKind.secret, 'Promote'),
    (GlyphKind.reconciler, 'Reconcile'),
    (GlyphKind.gate, 'Rollout'),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    // the board is 1000 wide; its height follows the pane, so the namespace takes the room left
    final double h = (1000 * size.height / math.max(1, size.width)).clamp(520.0, 760.0);
    final double s = math.min(size.width / 1000, size.height / h);
    canvas.save();
    canvas.translate((size.width - 1000 * s) / 2, math.min(24, (size.height - h * s) / 2));
    canvas.scale(s);
    _paint(canvas, h);
    canvas.restore();
  }

  TextPainter _tp(String text, TextStyle style) => TextPainter(text: TextSpan(text: text, style: style), textDirection: TextDirection.ltr)..layout();

  void _text(Canvas canvas, Offset at, String text, TextStyle style, {bool centre = true}) {
    final TextPainter tp = _tp(text, style);
    tp.paint(canvas, at - Offset(centre ? tp.width / 2 : 0, tp.height / 2));
  }

  Paint _stroke(Color c, double w) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = c;

  void _paint(Canvas canvas, double h) {
    final CiRun run = story.run;
    final String sha = run.sha7;
    // two short lines under each stage: what it is, then which one
    final List<(String, String)> details = [
      (run.branch ?? 'branch', sha),
      ('ARC runner', 'self-hosted'),
      ('BuildKit', 'rootless'),
      ('registry.local', story.digest),
      ('digest commit', story.target == null ? 'nothing deploys' : '${story.env} overlay'),
      (story.kustomization?.name ?? 'Flux', story.kustomization?.shortRevision ?? ''),
      (story.target == null ? 'no rollout' : story.workload, story.target == null ? '' : 'rev ${story.service?.revisions ?? '—'}'),
    ];
    String clip(String v) => v.length > 19 ? '${v.substring(0, 18)}…' : v;

    // which stage the change has reached, and how far into it (read live, or from the replay)
    int at = 0;
    for (final (i, f) in _stageAt.indexed) {
      if (u >= f) at = i;
    }
    final List<String>? read = states;
    if (read != null) {
      final int first = read.indexWhere((x) => x != 'done' && x != 'skipped');
      at = first < 0 ? 6 : first;
    }
    final double within = at < 6 ? ((u - _stageAt[at]) / (_stageAt[at + 1] - _stageAt[at])).clamp(0.0, 1.0) : 0.0;
    final bool ready = u >= _readyAt;
    final double fade = ready ? math.max(0.0, 1 - (u - _readyAt) / 0.08) : 1.0;

    // the track, and the ribbon on it: the change itself, in the tertiary role
    canvas.drawLine(const Offset(x0, ty), const Offset(x0 + dx * 6, ty), _stroke(LivePalette.hair, 2));
    final double hx = x0 + dx * (at + within);
    if (fade > 0) {
      canvas.drawRRect(RRect.fromLTRBR(x0 - 9, ty - 9, hx + 9, ty + 9, const Radius.circular(EstateShape.control)), Paint()..color = LivePalette.sea.withValues(alpha: 0.2 * fade));
      if (at < 6) canvas.drawLine(Offset(math.max(x0, hx - 28), ty), Offset(hx, ty), _stroke(LivePalette.sea.withValues(alpha: 0.55 * fade), 18));
    }
    for (final (i, st) in _stages.indexed) {
      final double x = x0 + dx * i;
      String state = read != null ? read[i] : (i < at || (i == 6 && ready) ? 'done' : (i == at ? 'live' : 'wait'));
      if (failedAt == i) state = 'failed';
      if (state == 'skipped') state = 'done';
      final bool failed = state == 'failed';
      if (selected == i) canvas.drawCircle(Offset(x, ty), 33, _stroke(LivePalette.ink, 1.6));
      final double pill = springs.step('stage$i', state == 'wait' ? 1 : 0, dt, MotionSpring.spatial, snap: reduce);
      final bool live = state == 'live';
      if (live && !reduce) {
        final double ring = fract(t * 0.9);
        canvas.drawCircle(Offset(x, ty), 30 + ring * 14, _stroke(LivePalette.sea.withValues(alpha: 0.6 * (1 - ring)), 2));
      }
      final Path shape = statusShape(Offset(x, ty), 23, pill: pill);
      canvas.drawPath(shape, Paint()..color = state == 'wait' ? LivePalette.paper : live ? LivePalette.seaSoft : failed ? LivePalette.emberContainer : LivePalette.white);
      final Color ink = state == 'wait' ? LivePalette.muted : live ? LivePalette.sea : failed ? LivePalette.ember : LivePalette.ink;
      canvas.drawPath(state == 'wait' ? dashPath(shape, 3, 3) : shape, _stroke(ink, 1.6));
      if (failed) {
        canvas.drawLine(Offset(x - 6, ty - 6), Offset(x + 6, ty + 6), _stroke(ink, 2.4));
        canvas.drawLine(Offset(x + 6, ty - 6), Offset(x - 6, ty + 6), _stroke(ink, 2.4));
      } else if (state == 'done') {
        canvas.drawPath(polylinePath([Offset(x - 7, ty + 0.5), Offset(x - 1.5, ty + 6), Offset(x + 8, ty - 6)]), _stroke(ink, 2.4));
      } else {
        canvas.drawPath(iconAt(st.$1, Offset(x, ty), 12), _stroke(ink, 1.6));
      }
      _text(canvas, Offset(x, ty + 46), st.$2, GoogleFonts.archivo(fontSize: 14, fontWeight: live ? FontWeight.w600 : FontWeight.w600, color: state == 'wait' ? LivePalette.muted : LivePalette.ink));
      _text(canvas, Offset(x, ty + 64), clip(details[i].$1), GoogleFonts.ibmPlexMono(fontSize: 10, color: LivePalette.muted));
      if (details[i].$2.isNotEmpty) _text(canvas, Offset(x, ty + 78), clip(details[i].$2), GoogleFonts.ibmPlexMono(fontSize: 10, color: LivePalette.muted));
    }

    // the namespace the ribbon pours into
    final Rect field = Rect.fromLTRB(110, 150, 890, h - 16);
    final double my = field.center.dy + 10;
    canvas.drawRRect(RRect.fromRectAndRadius(field, const Radius.circular(EstateShape.card)), Paint()..color = story.env == 'prod' ? LivePalette.fieldProd : LivePalette.fieldLab);
    canvas.drawRRect(RRect.fromRectAndRadius(field, const Radius.circular(EstateShape.card)), _stroke(LivePalette.hair, 1));
    _text(canvas, field.topLeft + const Offset(16, 18), '${story.namespace.toUpperCase()} · ${story.env.toUpperCase()}', GoogleFonts.ibmPlexMono(fontSize: 10.5, letterSpacing: 1.1, color: LivePalette.muted), centre: false);

    // the neighbours stay calm while the change lands: above and below the traffic's path
    final Set<String> seen = {};
    final List<ServiceNode> others = [
      for (final n in EstateData.nodes)
        if (n.namespace == story.namespace && !n.name.contains(story.workload.replaceFirst('quantlay-', '')) && seen.add(n.name)) n,
    ].take(6).toList();
    for (final (i, n) in others.indexed) {
      final Offset c = Offset(262 + (i % 3) * 110, i < 3 ? my - 112 : my + 104);
      canvas.drawCircle(c, 22, _stroke(LivePalette.hair, 1.4));
      canvas.drawCircle(c, 18, Paint()..color = LivePalette.white);
      canvas.drawCircle(c, 18, _stroke(LivePalette.ink.withValues(alpha: 0.5), 1.3));
      canvas.drawPath(iconAt(glyphKindOf(n), c, 11), _stroke(LivePalette.ink.withValues(alpha: 0.5), 1.3));
      _text(canvas, c + const Offset(0, 36), n.name.length > 16 ? '${n.name.substring(0, 15)}…' : n.name, GoogleFonts.archivo(fontSize: 11, color: LivePalette.muted));
    }

    // the workload: the old pod fades, the new pod morphs in, its readiness fails while it starts
    final Rect box = Rect.fromCenter(center: Offset(700, my), width: 300, height: 190);
    final Offset oldC = box.center + const Offset(-62, 18), newC = box.center + const Offset(62, 18);
    canvas.drawRRect(RRect.fromRectAndRadius(box, const Radius.circular(EstateShape.card)), Paint()..color = LivePalette.white);
    canvas.drawRRect(RRect.fromRectAndRadius(box, const Radius.circular(EstateShape.card)), _stroke(LivePalette.ink, 1.4));
    _text(canvas, box.topLeft + const Offset(18, 22), story.workload, GoogleFonts.archivo(fontSize: 15, fontWeight: FontWeight.w600, color: LivePalette.ink), centre: false);
    final int wanted = story.service?.wanted ?? 1;
    _text(canvas, box.topLeft + const Offset(18, 40), '${(story.service?.kind ?? 'Deployment').toLowerCase()} · $wanted replica${wanted == 1 ? '' : 's'}', GoogleFonts.ibmPlexMono(fontSize: 10, color: LivePalette.muted), centre: false);
    final bool rolling = at == 6;
    final double r = rolling ? ((u - _stageAt[6]) / (_readyAt - _stageAt[6])).clamp(0.0, 1.0) : 0.0;
    final bool swapped = ready || r > 0.62;
    final double oldOp = springs.step('old', rolling && r > 0.55 ? 0 : 1, dt, MotionSpring.effects, snap: reduce);
    final double oldR = springs.step('oldR', rolling && r > 0.55 ? 8 : 26, dt, MotionSpring.spatial, snap: reduce);
    final double newR = springs.step('newR', rolling && r > 0.06 ? 26 : 0, dt, MotionSpring.spatialFast, snap: reduce);
    final bool probe = rolling && r > 0.12 && r < 0.62;
    final (double amp, double sharp, _) = morphOf(probe ? GlyphStatus.warn : GlyphStatus.ok);
    final double a = springs.step('na', amp, dt, MotionSpring.spatialFast, snap: reduce), p = springs.step('np', sharp, dt, MotionSpring.spatial, snap: reduce);
    if (oldOp > 0.02) {
      final double rr = math.max(0.5, oldR);
      canvas.drawCircle(oldC, rr, Paint()..color = LivePalette.white.withValues(alpha: oldOp));
      canvas.drawCircle(oldC, rr, _stroke(LivePalette.ink.withValues(alpha: oldOp), 1.5));
      canvas.drawPath(iconAt(GlyphKind.basin, oldC, rr * 0.6), _stroke(LivePalette.ink.withValues(alpha: oldOp), 1.4));
      _text(canvas, oldC + const Offset(0, 46), rolling ? 'old ReplicaSet' : 'serving', GoogleFonts.ibmPlexMono(fontSize: 10, color: LivePalette.muted.withValues(alpha: oldOp)));
    }
    if (newR > 0.6) {
      final Color ink = probe ? LivePalette.brass : LivePalette.ink;
      final Path shape = statusShape(newC, newR, amp: a, sharp: p, rot: probe ? t * 0.12 : 0);
      canvas.drawPath(shape, Paint()..color = probe ? LivePalette.brassSoft : LivePalette.white);
      canvas.drawPath(shape, _stroke(ink, 1.6));
      canvas.drawPath(iconAt(GlyphKind.basin, newC, newR * 0.6), _stroke(ink, 1.4));
      _text(canvas, newC + const Offset(0, 46), 'new ReplicaSet', GoogleFonts.ibmPlexMono(fontSize: 10, color: LivePalette.ink));
      if (probe) _text(canvas, newC + const Offset(0, 62), 'probe failing · starting', GoogleFonts.ibmPlexMono(fontSize: 10, color: LivePalette.brassDeep));
      if (ready) _text(canvas, newC + const Offset(0, 62), 'Ready · serving', GoogleFonts.ibmPlexMono(fontSize: 10, fontWeight: FontWeight.w500, color: LivePalette.ink));
    }

    // the ribbon leaves the rollout stage, runs down outside the fence, and pours into the new pod
    if (rolling && fade > 0) {
      final List<Offset> pour = smoothThrough([
        const Offset(x0 + dx * 6 + 26, ty),
        const Offset(x0 + dx * 6 + 62, ty + 40),
        Offset(x0 + dx * 6 + 64, field.top + 24),
        Offset(newC.dx + 44, box.top - 16),
        newC - const Offset(0, 34),
      ]);
      final double reach = ((u - _stageAt[6]) / 0.08).clamp(0.0, 1.0);
      canvas.drawPath(polylinePath(slicePolyline(pour, 0, reach, steps: 30)), _stroke(LivePalette.sea.withValues(alpha: 0.2 * fade), 14));
      canvas.drawPath(polylinePath(slicePolyline(pour, math.max(0, reach - 0.12), reach, steps: 10)), _stroke(LivePalette.sea.withValues(alpha: 0.5 * fade), 14));
      for (int i = 0; i < 6; i++) {
        canvas.drawCircle(pointAlong(pour, fract(i / 6 + t * 0.35) * reach), 2.4, Paint()..color = LivePalette.white.withValues(alpha: 0.9 * fade));
      }
    }

    // requests keep arriving through the gate: the old pod answers until the new one is Ready
    final Offset gate = Offset(field.left + 46, my + 18);
    canvas.drawCircle(gate, 18, Paint()..color = LivePalette.white);
    canvas.drawCircle(gate, 18, _stroke(LivePalette.ink.withValues(alpha: 0.6), 1.3));
    canvas.drawPath(iconAt(GlyphKind.gate, gate, 11), _stroke(LivePalette.ink.withValues(alpha: 0.6), 1.3));
    final Offset target = (swapped ? newC : oldC) - const Offset(30, 0);
    final List<Offset> into = hCurve(gate + const Offset(22, 0), target);
    canvas.drawPath(polylinePath(into), _stroke(LivePalette.ink.withValues(alpha: 0.35), 1.2));
    for (int i = 0; i < 4; i++) {
      canvas.drawCircle(pointAlong(into, fract(i / 4 + t * 0.5)), 1.9, Paint()..color = LivePalette.ink.withValues(alpha: 0.8));
    }
  }

  @override
  bool shouldRepaint(_FrontPainter old) => true;
}

/// Beside the front: the promote action, the runs, Flux, the open pull requests.
class _DeliveryPane extends StatelessWidget {
  const _DeliveryPane();

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final List<CiRun> ci = [...EstateData.ci]..sort((a, b) => (b.at ?? '').compareTo(a.at ?? ''));
    final List<Kustomization> ks = EstateData.kustomizations;
    final List<DeliveryPr> prs = EstateData.prs;
    final int ready = ks.where((k) => k.ready).length;
    // the pane's ground is a coloured box: the list tiles need their own Material for ink
    return Material(
      type: MaterialType.transparency,
      child: ListView(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
      children: [
        Row(
          children: [
            Expanded(child: Text('DELIVERY · ${ks.isEmpty ? 'FLUX NOT READ' : 'FLUX ${ks.first.shortRevision}'}', style: GoogleFonts.ibmPlexMono(fontSize: 11, letterSpacing: 0.9, color: LivePalette.muted))),
            IconButton(tooltip: 'Close the pane (the drawing takes the width)', visualDensity: VisualDensity.compact, onPressed: state.togglePane, icon: const Icon(Icons.keyboard_double_arrow_right, size: 20)),
          ],
        ),
        Text(ks.isEmpty ? 'Every change arrives as a front.' : ready == ks.length ? 'All $ready Kustomizations at one revision.' : '${ks.length - ready} of ${ks.length} Kustomizations still reconciling.',
            style: GoogleFonts.newsreader(fontSize: 30, height: 1.18, fontWeight: FontWeight.w500, letterSpacing: -0.3, color: LivePalette.ink)),
        const SizedBox(height: 10),
        Text('A ribbon runs from the merge through the runner, the build and the registry into the namespace. New pods morph in, old ones fade, and the ribbon fades once the rollout is Ready.', style: GoogleFonts.archivo(fontSize: 14, height: 1.42, color: LivePalette.inkSoft)),
        const SizedBox(height: 14),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: LivePalette.ink, foregroundColor: LivePalette.paper, minimumSize: const Size(0, 44)),
          onPressed: state.promoting || !state.isLive ? null : () => state.promote(),
          icon: const Icon(Icons.call_merge),
          label: Text(state.promoting ? 'Opening the pull request…' : 'Promote development → main'),
        ),
        Padding(padding: const EdgeInsets.only(top: 6), child: Text('Opens a pull request on quantlay-infra; prod moves when you merge it.', style: GoogleFonts.archivo(fontSize: 12, color: LivePalette.muted))),
        const SizedBox(height: 18),
        Text('RUNS', style: GoogleFonts.ibmPlexMono(fontSize: 11, letterSpacing: 0.9, color: LivePalette.muted)),
        for (final r in ci.take(6))
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            leading: Icon(r.bad ? Icons.error_outline : r.conclusion == null ? Icons.timelapse : Icons.check_circle_outline, color: r.bad ? LivePalette.ember : LivePalette.ink),
            title: Text('${r.name} · ${r.branch ?? ''} · ${r.event == 'pull_request' ? 'PR' : r.event ?? ''}', style: GoogleFonts.archivo(fontSize: 14, fontWeight: FontWeight.w600, color: LivePalette.ink)),
            subtitle: Text('${r.repo.split('/').last}${r.sha == null ? '' : ' · ${r.sha!.substring(0, math.min(7, r.sha!.length))}'}', style: GoogleFonts.archivo(fontSize: 12, color: LivePalette.muted)),
            trailing: Text(r.at == null ? '' : clockWords(r.at), style: GoogleFonts.ibmPlexMono(fontSize: 12, color: LivePalette.ink)),
            selected: state.deliveryRun == r.key,
            selectedTileColor: LivePalette.tonal,
            // the run on the page: its stages, steps and logs
            onTap: () => state.openDeploy(r.key),
          ),
        const SizedBox(height: 14),
        Text('FLUX', style: GoogleFonts.ibmPlexMono(fontSize: 11, letterSpacing: 0.9, color: LivePalette.muted)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final k in ks)
              Chip(
                avatar: Icon(k.ready ? Icons.check : k.suspended ? Icons.pause : Icons.sync, size: 16, color: k.ready ? LivePalette.ink : LivePalette.brassDeep),
                label: Text(k.name),
                backgroundColor: k.ready ? LivePalette.white : LivePalette.brassSoft,
                side: const BorderSide(color: LivePalette.outline),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(EstateShape.control)),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Text('OPEN PULL REQUESTS · ${prs.length}', style: GoogleFonts.ibmPlexMono(fontSize: 11, letterSpacing: 0.9, color: LivePalette.muted)),
        if (prs.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text('None open.', style: GoogleFonts.archivo(fontSize: 13, color: LivePalette.muted))),
        for (final pr in prs.take(5))
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text('#${pr.number} ${pr.title}', maxLines: 1, overflow: TextOverflow.ellipsis, style: GoogleFonts.archivo(fontSize: 14, fontWeight: FontWeight.w600, color: LivePalette.ink)),
            subtitle: Text('${pr.repo.split('/').last} · ${pr.head ?? ''} → ${pr.base ?? ''}', style: GoogleFonts.archivo(fontSize: 12, color: LivePalette.muted)),
            trailing: TextButton(onPressed: () => state.viewPrCode(pr), child: const Text('Code')),
          ),
      ],
      ),
    );
  }
}

/// Nothing deploying: the page rests. It says when the last deploy was, and lists the past ones
/// (and the other pipelines) to replay stage by stage with their logs.
class _Quiet extends StatelessWidget {
  const _Quiet();

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final List<CiRun> runs = [...EstateData.ci]..sort((a, b) => (b.at ?? '').compareTo(a.at ?? ''));
    final List<CiRun> deploys = [for (final r in runs) if (DeployTarget.of(r) != null) r];
    final List<CiRun> pipelines = [for (final r in runs) if (DeployTarget.of(r) == null) r];
    final CiRun? last = deploys.firstOrNull;
    Widget row(CiRun r) {
      final DeployTarget? t = DeployTarget.of(r);
      return ListTile(
        key: ValueKey('past:${r.key}'),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(EstateShape.card)),
        leading: Icon(r.bad ? Icons.error_outline : r.inFlight ? Icons.timelapse : Icons.check_circle_outline, color: r.bad ? LivePalette.ember : LivePalette.ink),
        title: Text('${r.name} ${r.sha7}${t == null ? ' · ${r.branch ?? ''} · ${r.event == 'pull_request' ? 'PR checks' : r.event ?? ''}' : ' → ${t.where}'}', style: GoogleFonts.archivo(fontSize: 14, fontWeight: FontWeight.w600, color: LivePalette.ink)),
        subtitle: Text([r.repo.split('/').last, ?r.title, ?r.actor].join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: GoogleFonts.archivo(fontSize: 12, color: LivePalette.muted)),
        trailing: Text('${clockWords(r.at)} · ${r.outcome}', style: GoogleFonts.ibmPlexMono(fontSize: 11.5, color: r.bad ? LivePalette.emberDeep : LivePalette.inkSoft)),
        onTap: () => state.openDeploy(r.key),
      );
    }

    Widget caption(String text) => Padding(padding: const EdgeInsets.fromLTRB(12, 18, 12, 6), child: Text(text, style: GoogleFonts.ibmPlexMono(fontSize: 11, letterSpacing: 0.9, color: LivePalette.muted)));
    return Material(
      type: MaterialType.transparency,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
        children: [
          Row(
            children: [
              const Icon(Icons.check_circle_outline, size: 28, color: LivePalette.ink),
              const SizedBox(width: 12),
              Expanded(child: Text('Nothing is deploying.', style: GoogleFonts.newsreader(fontSize: 30, fontWeight: FontWeight.w500, color: LivePalette.ink))),
              if (!state.paneOpen) const PaneButton(),
            ],
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.only(left: 40),
            child: Text(
              last == null
                  ? 'No deploy read yet. A push to development deploys to lab, a merge to main to prod; it appears here, live, the moment its pipeline starts.'
                  : 'The last deploy: ${last.name} ${last.sha7} → ${DeployTarget.of(last)!.where}, ${clockWords(last.at)}, ${last.outcome}. A new one appears here live the moment its pipeline starts; pick a past one to replay it stage by stage with its logs.',
              style: GoogleFonts.archivo(fontSize: 14, height: 1.45, color: LivePalette.inkSoft),
            ),
          ),
          caption('PAST DEPLOYS · ${deploys.length}'),
          if (deploys.isEmpty) Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Text('None in the runs read.', style: GoogleFonts.archivo(fontSize: 13, color: LivePalette.muted))),
          for (final r in deploys) row(r),
          if (pipelines.isNotEmpty) ...[
            caption('OTHER PIPELINES · CHECKS AND BUILDS THAT DEPLOY NOTHING'),
            for (final r in pipelines.take(8)) row(r),
          ],
        ],
      ),
    );
  }
}

/// One stage's logs, under the drawing. CI stages read GitHub: the stage's steps with their
/// state (live, every 4 s) and each finished job's log cut to those steps (GitHub publishes a
/// job's log when the job ends). The other stages read the cluster live: the registry's lines
/// for the image, Flux's lines for the Kustomization, the workload's events and newest pod.
class _StageLogs extends StatefulWidget {
  const _StageLogs({super.key, required this.story, required this.stage, required this.onClose});
  final DeployStory story;
  final DeployStage stage;
  final VoidCallback onClose;

  @override
  State<_StageLogs> createState() => _StageLogsState();
}

class _StageLogsState extends State<_StageLogs> {
  final Map<int, String> _jobLog = {}, _jobWhy = {};
  final Set<int> _reading = {};
  List<String> _cluster = const [];
  String? _note, _error;
  DateTime? _readAt;
  bool _follow = false, _loading = false;
  Timer? _poll;
  final ScrollController _scroll = ScrollController();

  CiRun get _run => widget.story.run;

  @override
  void initState() {
    super.initState();
    _follow = widget.story.live;
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    _poll = Timer.periodic(const Duration(seconds: 3), (_) {
      if (_follow) _load();
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  /// Seconds back to the run's start, with a minute either side: the window the cluster's logs
  /// are read over (lines older than a pod are gone with it).
  int get _since {
    final DateTime? at = DateTime.tryParse(_run.createdAt ?? _run.startedAt ?? _run.at ?? '');
    if (at == null) return 3600;
    return math.max(120, DateTime.now().toUtc().difference(at.toUtc()).inSeconds + 60);
  }

  String get _imageRepo => switch (_run.name) { 'web' => 'quantlay/web', 'data' => 'quantlay/data', 'sources' => 'quantlay/sources', final n => 'quantlay/$n' };

  Future<String?> _pod(OpsApi api, String ns, String name, String kind) async {
    final Map<String, dynamic> out = await api.workload(ns, name, kind);
    final List pods = out['pods'] as List? ?? const [];
    return pods.isEmpty ? null : (pods.first as Map)['name']?.toString();
  }

  Future<void> _load() async {
    final ConsoleState state = ConsoleScope2.of(context);
    final OpsApi? api = state.api;
    if (api == null || _loading) return;
    _loading = true;
    try {
      if (widget.stage.fromCi) {
        // the steps come with the page's 4 s read; each finished job's log once
        for (final j in widget.story.jobs ?? const <RunJob>[]) {
          if (!j.done || j.skipped || _jobLog.containsKey(j.id) || _reading.contains(j.id)) continue;
          if (!j.steps.any((s) => s.stage == widget.stage && !s.skipped)) continue;
          _reading.add(j.id);
          final Map<String, dynamic> out = await api.jobLog(_run.repo, j.id);
          _reading.remove(j.id);
          if (out['available'] == true) {
            _jobLog[j.id] = out['log']?.toString() ?? '';
          } else {
            _jobWhy[j.id] = out['why']?.toString() ?? 'no log';
          }
        }
        _note = 'From GitHub: the steps update every 4 s; a job\'s log appears when the job ends.';
      } else {
        final DeployTarget? t = widget.story.target;
        switch (widget.stage) {
          case DeployStage.registry:
            final String? pod = await _pod(api, 'infra', 'registry', 'deployment');
            if (pod == null) throw StateError('no registry pod');
            final Map<String, dynamic> out = await api.logs('infra', pod, tailLines: 2000, sinceSeconds: _since);
            // the access lines only (the structured duplicates say the same): pushes (PUT,
            // PATCH, POST) are the build's, pulls (GET, HEAD) the rollout's
            _cluster = [
              for (final l in (out['log']?.toString() ?? '').split('\n'))
                if (l.contains('/v2/$_imageRepo/') && _access.hasMatch(l)) _registryLine(l),
            ];
            _note = 'From the registry\'s log (infra/$pod): requests for $_imageRepo since the run began.';
          case DeployStage.reconcile:
            final String name = t?.kustomization ?? '';
            final String? pod = await _pod(api, 'flux-system', 'kustomize-controller', 'deployment');
            if (pod == null) throw StateError('no kustomize-controller pod');
            final Map<String, dynamic> out = await api.logs('flux-system', pod, tailLines: 2000, sinceSeconds: _since);
            _cluster = [for (final l in (out['log']?.toString() ?? '').split('\n')) if (l.contains('"name":"$name"')) _fluxLine(l)];
            final Kustomization? k = widget.story.kustomization;
            if (k != null) _cluster = [..._cluster, '— now: ${k.statusWord} · ${k.shortRevision} · ${k.message}'];
            _note = 'From Flux\'s kustomize-controller (flux-system/$pod): the Kustomization $name since the run began.';
          case DeployStage.rollout:
            if (t == null) {
              _cluster = const [];
              _note = 'This pipeline deploys nothing.';
              break;
            }
            final WorkloadDetail d = WorkloadDetail.fromJson(await api.workload(t.namespace, t.workload, t.kind));
            final List<String> lines = [for (final e in d.events.reversed) e.line];
            final PodRow? pod = d.pods.where((p) => p.ready).firstOrNull ?? d.pods.firstOrNull;
            if (pod != null) {
              final Map<String, dynamic> out = await api.logs(t.namespace, pod.name, tailLines: 200, sinceSeconds: _since);
              lines.add('— ${pod.name} on ${pod.node ?? '?'} · ${pod.ready ? 'ready' : 'not ready'}');
              lines.addAll((out['log']?.toString() ?? '').split('\n').where((l) => l.isNotEmpty));
            }
            _cluster = lines;
            _note = 'From the cluster: ${t.namespace}/${t.workload}\'s events, then its newest pod\'s log since the run began.';
          default:
        }
      }
      _error = null;
      _readAt = DateTime.now();
    } catch (e) {
      _error = ConsoleState.errorWords(e);
    } finally {
      _loading = false;
      if (mounted) setState(() {});
      if (_follow) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
        });
      }
    }
  }

  static final RegExp _access = RegExp(r'\[(.+?)\] "(\w+) (\S+)[^"]*" (\d+)');

  /// A registry access line, short: the time, the method, the path (its query dropped), the status.
  static String _registryLine(String l) {
    final RegExpMatch? m = _access.firstMatch(l);
    return m == null ? l : '${m[1]}  ${m[2]} ${m[3]!.split('?').first}  ${m[4]}';
  }

  /// A Flux JSON log line as `time  message  revision`.
  static String _fluxLine(String l) {
    final RegExpMatch? ts = RegExp(r'"ts":"([^"]+)"').firstMatch(l), msg = RegExp(r'"msg":"([^"]+)"').firstMatch(l), rev = RegExp(r'"revision":"([^"]+)"').firstMatch(l);
    if (msg == null) return l;
    return '${ts?[1] ?? ''}  ${msg[1]}${rev == null ? '' : '  ${rev[1]}'}';
  }

  /// The lines on show: for a CI stage, each step's header and its lines.
  List<(String, bool)> _lines() {
    if (!widget.stage.fromCi) return [for (final l in _cluster) (l, false)];
    final List<(String, bool)> out = [];
    for (final j in widget.story.jobs ?? const <RunJob>[]) {
      final List<RunStep> steps = [for (final s in j.steps) if (s.stage == widget.stage && !s.skipped) s];
      if (steps.isEmpty) continue;
      if (widget.stage == DeployStage.runner) out.add(('▸ job ${j.name} · runner ${j.runner ?? 'not assigned yet'} · ${j.status ?? ''}', true));
      for (final st in steps) {
        final String took = st.startedAt != null && st.completedAt != null ? ' · ${st.completedAt!.difference(st.startedAt!).inSeconds}s' : '';
        out.add(('▸ ${j.name} / ${st.name} · ${st.running ? 'running' : st.conclusion ?? st.status ?? 'waiting'}$took', true));
        final String? log = _jobLog[j.id];
        if (log != null) {
          out.addAll([for (final l in stepLines(log, st)) (l, false)]);
        } else if (st.done || st.running) {
          out.add(('  ${_jobWhy[j.id] ?? (j.done ? 'reading the job\'s log…' : 'GitHub publishes this job\'s log when it ends.')}', false));
        }
      }
    }
    if (out.isEmpty) {
      out.add((
        _run.id == null
            ? 'The ops service in the cluster does not serve CI steps and logs yet (it sends runs without their GitHub id); they appear once it is updated. GitHub ↗ above opens the run meanwhile.'
            : widget.story.jobs == null
                ? 'Reading the run\'s steps…'
                : 'No step of this run belongs to ${widget.stage.label.toLowerCase()}.',
        false
      ));
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final List<(String, bool)> lines = _lines();
    return Material(
      color: LivePalette.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(EstateShape.card), side: const BorderSide(color: LivePalette.hair)),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
            child: Row(
              spacing: 8,
              children: [
                Expanded(
                  child: Text('${widget.stage.label.toUpperCase()} · LOGS · ${_run.name} ${_run.sha7}${_readAt == null ? '' : ' · READ ${clockWords(_readAt!.millisecondsSinceEpoch / 1000, seconds: true)}'}',
                      overflow: TextOverflow.ellipsis, style: GoogleFonts.ibmPlexMono(fontSize: 11, letterSpacing: 0.8, color: LivePalette.ink)),
                ),
                FilterChip(label: Text('Live', style: GoogleFonts.ibmPlexMono(fontSize: 10.5)), selected: _follow, visualDensity: VisualDensity.compact, tooltip: 'Read again every 3 s', onSelected: (v) => setState(() => _follow = v)),
                IconButton(
                  tooltip: 'Copy these logs',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.content_copy, size: 18),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: [for (final l in lines) l.$1].join('\n')));
                    state.showToast('Copied ${lines.length} lines of ${widget.stage.label.toLowerCase()}');
                  },
                ),
                IconButton(tooltip: 'Close the logs', visualDensity: VisualDensity.compact, icon: const Icon(Icons.close, size: 18), onPressed: widget.onClose),
              ],
            ),
          ),
          const Divider(height: 1, color: LivePalette.hair),
          Expanded(
            child: SelectionArea(
              child: SingleChildScrollView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Text.rich(
                  TextSpan(children: [
                    if (_error != null) TextSpan(text: '$_error\n', style: GoogleFonts.ibmPlexMono(fontSize: 11, color: LivePalette.emberDeep)),
                    for (final (i, (l, head)) in lines.indexed)
                      TextSpan(
                        text: i == lines.length - 1 ? l : '$l\n',
                        style: GoogleFonts.ibmPlexMono(fontSize: 10.5, height: 1.5, fontWeight: head ? FontWeight.w500 : FontWeight.w400, color: head ? LivePalette.ink : RegExp(r'error|ERR|FAIL|fatal|panic', caseSensitive: false).hasMatch(l) ? LivePalette.emberDeep : LivePalette.inkSoft),
                      ),
                  ]),
                ),
              ),
            ),
          ),
          if (_note != null)
            Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 8), child: Text(_note!, style: GoogleFonts.archivo(fontSize: 11.5, color: LivePalette.muted))),
        ],
      ),
    );
  }
}
