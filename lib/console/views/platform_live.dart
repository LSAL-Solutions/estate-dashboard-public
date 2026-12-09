import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/estate_theme.dart';
import '../console_state.dart';
import '../frame/live_frame.dart';
import '../live/board.dart';
import '../live/cluster_scene.dart';
import '../live/geometry.dart';
import '../live/glyph.dart';
import '../live/palette.dart';
import '../live/zoomable_board.dart';
import '../model/estate_data.dart';
import '../overlays/table_view.dart';

/// The Platform destination: the platform as a body with orbits. The shared services sit inside
/// it as gravity wells (OpenBao, NATS, Garage, the registry, Flux, Linkerd, the runners, the
/// kube system); every team's namespace is a planet whose orbit closes in the more of the paved
/// road it rides, sized by its workloads and filled by its share on the road, with a tick for
/// each workload made by hand. Faint lines are the wells a team draws on. The golden path is a
/// transfer orbit: a feature branch, development into lab, main into prod.
class PlatformLive extends StatelessWidget {
  const PlatformLive({super.key, required this.supportingWidth});
  final double supportingWidth;

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final bool table = state.showAs == ShowAs.list;
    final List<PlatformService> services = EstateData.platformServices;
    final int road = services.where((s) => s.onRoad).length;
    return TwoPanes(
      primary: Padding(
        padding: const EdgeInsets.fromLTRB(24, 18, 24, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              spacing: 12,
              children: [
                Flexible(
                  child: Text(
                    services.isEmpty ? 'No workloads read' : '$road of ${services.length} workloads on the paved road',
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.archivo(fontSize: 16, fontWeight: FontWeight.w600, color: LivePalette.ink),
                  ),
                ),
                const Spacer(),
                SegmentedButton<ShowAs>(
                  segments: const [ButtonSegment(value: ShowAs.map, label: Text('Orbits')), ButtonSegment(value: ShowAs.list, label: Text('Table'))],
                  selected: {state.showAs},
                  onSelectionChanged: (s) => state.setShowAs(s.first),
                ),
                if (!state.paneOpen)
                  const PaneButton(),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(child: table ? const TableView() : const _Orbits()),
          ],
        ),
      ),
      supporting: const _PlatformPane(),
      supportingWidth: supportingWidth,
      open: state.paneOpen,
    );
  }
}

/// A shared service drawn as a well inside the platform.
class _Well {
  _Well(this.label, this.team, this.kind, this.at);
  final String label;
  final String team;
  final GlyphKind kind;
  final Offset at;
}

/// A team's namespace in orbit.
class _Planet {
  _Planet(this.team, this.at, this.orbit, this.size);
  final Team team;
  final Offset at;
  final double orbit;
  final double size;
  double get share => team.of == 0 ? 0 : team.road / team.of;
}

/// Where everything sits at a moment: the wells fixed, the planets drifting on their orbits.
class _Sky {
  _Sky(this.height, double t) {
    centre = Offset(470, height / 2 + 8);
    // the wells, for the platform namespaces this estate has
    final Set<String> teams = {for (final t in EstateData.teams) t.name, for (final s in EstateData.platformServices) s.team};
    final List<(String, String, String?, GlyphKind)> present = [
      for (final w in _wellDefs)
        if (teams.contains(w.$2) && (w.$3 == null || EstateData.platformServices.any((s) => s.team == w.$2 && s.name.contains(w.$3!)))) w,
    ];
    for (final (i, w) in present.indexed) {
      final double a = i / math.max(1, present.length) * 2 * math.pi - math.pi / 2;
      wells.add(_Well(w.$1, w.$2, w.$4, centre + Offset(math.cos(a), math.sin(a)) * 70));
    }
    // the planets: every other namespace, held closer the more of the road it rides
    final List<Team> orbiting = [for (final t in EstateData.teams) if (!wellSpaces.contains(t.name) && t.of > 0) t]..sort((a, b) => a.name.compareTo(b.name));
    final double far = math.min(centre.dx - 70, (height / 2 - 78) / 0.86);
    for (final (i, team) in orbiting.indexed) {
      final double share = team.of == 0 ? 0 : team.road / team.of;
      final double orbit = (172 + (1 - share) * 300).clamp(172.0, math.max(172.0, far));
      final double a = (-62 + i * 360 / orbiting.length + 2.2 * math.sin(t * 0.35 + i * 1.7)) * math.pi / 180;
      planets.add(_Planet(team, centre + Offset(math.cos(a) * orbit, math.sin(a) * orbit * 0.86), orbit, math.min(34, 10 + 2.4 * team.of)));
    }
  }

  static const Set<String> wellSpaces = {...ClusterScene.platformNamespaces, 'datalake'};

  /// label, the namespace it stands for, a name its workload carries (for two wells in one
  /// namespace), the icon.
  static const List<(String, String, String?, GlyphKind)> _wellDefs = [
    ('openbao', 'shared-services', null, GlyphKind.vault),
    ('nats', 'infra', 'nats', GlyphKind.queue),
    ('garage', 'datalake', null, GlyphKind.store),
    ('registry', 'infra', 'registry', GlyphKind.registry),
    ('flux', 'flux-system', null, GlyphKind.reconciler),
    ('linkerd', 'linkerd', null, GlyphKind.identity),
    ('runners', 'arc-runners', null, GlyphKind.builder),
    ('kube', 'kube-system', null, GlyphKind.orchestrator),
  ];

  final double height;
  late final Offset centre;
  final List<_Well> wells = [];
  final List<_Planet> planets = [];

  _Planet? planet(String name) => planets.where((p) => p.team.name == name).firstOrNull;

  /// The wells each team draws on: any line of the estate between its workloads and a well's.
  late final Map<String, Set<String>> uses = () {
    final Map<String, Set<String>> out = {};
    String? wellOf(ServiceNode n) {
      final String? ns = n.namespace;
      if (ns == null || !wellSpaces.contains(ns)) return null;
      for (final w in wells) {
        if (w.team == ns && (ns != 'infra' || n.name.contains(w.label == 'nats' ? 'nats' : 'registry'))) return w.label;
      }
      return null;
    }

    void link(String from, String to) {
      final ServiceNode? a = EstateData.nodeOrNull(from), b = EstateData.nodeOrNull(to);
      if (a == null || b == null) return;
      for (final (p, q) in [(a, b), (b, a)]) {
        final String? ns = p.namespace, well = wellOf(q);
        if (ns != null && well != null && planet(ns) != null) out.putIfAbsent(ns, () => {}).add(well);
      }
    }

    for (final e in EstateData.edges) {
      link(e.from, e.to);
    }
    for (final k in ClusterScene.knownFlows) {
      link(k.$1, k.$2);
    }
    return out;
  }();

  /// The services of the selected team as moons around its planet.
  List<(PlatformService, Offset)> moons(String? team) {
    final _Planet? p = team == null ? null : planet(team);
    if (p == null) return const [];
    final List<PlatformService> list = [for (final s in EstateData.platformServices) if (s.team == team) s];
    return [
      for (final (i, s) in list.indexed) (s, p.at + Offset.fromDirection(-math.pi / 2 + i * 2 * math.pi / math.max(1, list.length), p.size + 18)),
    ];
  }

  /// What sits under a board point: a moon, a planet, or a well.
  (String, String)? hit(Offset b, String? team) {
    for (final (s, at) in moons(team)) {
      if ((b - at).distance < 10) return ('service', s.id);
    }
    for (final p in planets) {
      if ((b - p.at).distance < p.size + 8) return ('team', p.team.name);
    }
    for (final w in wells) {
      if ((b - w.at).distance < 20) return ('team', w.team);
    }
    return null;
  }
}

class _Orbits extends StatefulWidget {
  const _Orbits();

  @override
  State<_Orbits> createState() => _OrbitsState();
}

class _OrbitsState extends State<_Orbits> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker((e) => _t.value = e.inMicroseconds / 1e6);
  final ValueNotifier<double> _t = ValueNotifier(0);
  final BoardLabels _labels = BoardLabels();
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
    _labels.dispose();
    super.dispose();
  }

  double get _now => _reduce ? 3.2 : _t.value;

  (String, String)? _hit(Size size, Offset local, String? team) {
    final double h = BoardFit.heightFor(size, min: 640);
    return _Sky(h, _now).hit(BoardFit(size, h).toBoard(local), team);
  }

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    return LayoutBuilder(builder: (context, c) {
      // the orbits are a board in the Estate map's viewport: pointers arrive in board units
      final Size board = Size(1000, BoardFit.heightFor(ZoomableBoard.room(context, c), min: 640));
      return ZoomableBoard(
        board: board,
        child: MouseRegion(
          cursor: _hover == null ? MouseCursor.defer : SystemMouseCursors.click,
          onHover: (e) {
            final String? id = _hit(board, e.localPosition, state.pteam)?.$2;
            if (id != _hover) setState(() => _hover = id);
          },
          onExit: (_) => setState(() => _hover = null),
          child: GestureDetector(
            onTapUp: (e) {
              final (String, String)? hit = _hit(board, e.localPosition, state.pteam);
              if (hit == null) return;
              if (hit.$1 == 'service') {
                state.selectPlatformService(hit.$2);
              } else {
                state.selectTeam(hit.$2);
              }
              if (!state.paneOpen) state.togglePane();
            },
            child: ValueListenableBuilder<double>(
              valueListenable: _t,
              builder: (context, _, _) => CustomPaint(size: board, painter: _OrbitsPainter(sky: _Sky(board.height, _now), fit: BoardFit(board, board.height), t: _now, team: state.pteam, service: state.pteam == null ? state.psel : null, hover: _hover, labels: _labels)),
            ),
          ),
        ),
      );
    });
  }
}

class _OrbitsPainter extends CustomPainter {
  _OrbitsPainter({required this.sky, required this.fit, required this.t, required this.team, required this.service, required this.hover, required this.labels});
  final _Sky sky;
  final BoardFit fit;
  final double t;
  final String? team;
  final String? service;
  final String? hover;
  final BoardLabels labels;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    fit.apply(canvas);
    _paint(canvas);
    canvas.restore();
  }

  Path _wedge(Offset c, double r, double frac) {
    if (frac >= 0.999) return Path()..addOval(Rect.fromCircle(center: c, radius: r));
    if (frac <= 0.001) return Path();
    return Path()
      ..moveTo(c.dx, c.dy)
      ..arcTo(Rect.fromCircle(center: c, radius: r), -math.pi / 2, frac * 2 * math.pi, false)
      ..close();
  }

  void _paint(Canvas canvas) {
    final Offset c = sky.centre;
    labels.draw(canvas, const Offset(24, 24), 'ORBIT = SHARE OF THE PAVED ROAD · PLANET = WORKLOADS · FILL = ON THE ROAD · TICKS = MADE BY HAND', size: 9.5, spacing: 0.8, color: LivePalette.muted);

    // orbits, faint and dashed
    for (final p in sky.planets) {
      final Rect oval = Rect.fromCenter(center: c, width: p.orbit * 2, height: p.orbit * 2 * 0.86);
      canvas.drawPath(dashPath(Path()..addOval(oval), 2, 5), boardStroke(LivePalette.hair, p.team.name == team ? 1.8 : 1.2));
    }

    // the wells each team draws on
    final Map<String, Offset> wellAt = {for (final w in sky.wells) w.label: w.at};
    for (final p in sky.planets) {
      for (final w in sky.uses[p.team.name] ?? const <String>{}) {
        final Offset? to = wellAt[w];
        if (to == null) continue;
        final bool lit = p.team.name == team || p.team.name == hover;
        canvas.drawPath(dashPath(polylinePath([p.at, to]), 1, 4), boardStroke(LivePalette.ink.withValues(alpha: lit ? 0.45 : 0.16), 1));
      }
    }

    // the platform: a body with three faint halos, the shared services inside as wells
    canvas.drawCircle(c, 114, Paint()..color = LivePalette.quiet);
    for (int g = 1; g <= 3; g++) {
      canvas.drawCircle(c, 114 + g * 7.0, boardStroke(LivePalette.hair.withValues(alpha: 0.9 - g * 0.25), 1));
    }
    labels.draw(canvas, c, 'THE PLATFORM', size: 8.5, spacing: 1.4, color: LivePalette.muted, align: TextAlign.center);
    for (final (i, w) in sky.wells.indexed) {
      final double dent = 0.5 + 0.5 * math.sin(t * 1.3 + i);
      final bool on = w.team == team || w.team == hover;
      canvas.drawCircle(w.at, 20 + dent * 3, boardStroke(on ? LivePalette.ink.withValues(alpha: 0.5) : LivePalette.hair, 1));
      canvas.drawCircle(w.at, 15, Paint()..color = LivePalette.white);
      canvas.drawCircle(w.at, 15, boardStroke(LivePalette.ink, on ? 2 : 1.4));
      canvas.drawPath(iconAt(w.kind, w.at, 9), boardStroke(LivePalette.ink, 1.3));
      labels.draw(canvas, w.at + const Offset(0, 28), w.label, size: 10, weight: FontWeight.w600, mono: false, align: TextAlign.center, halo: LivePalette.quiet);
    }

    // the golden path: a transfer orbit from a feature branch through lab into prod
    final _Planet? lab = sky.planet('quantlay-lab'), prod = sky.planet('quantlay');
    if (lab != null && prod != null) {
      // a transfer orbit: in from outside to lab, then round the platform's far side of neither
      // planet to prod, the radius easing from one orbit to the other
      double angle(Offset p) => math.atan2((p.dy - c.dy) / 0.86, p.dx - c.dx);
      Offset on(double a, double r) => c + Offset(math.cos(a) * r, math.sin(a) * r * 0.86);
      final double aLab = angle(lab.at);
      double aProd = angle(prod.at);
      // the shorter way round
      while (aProd - aLab > math.pi) {
        aProd -= 2 * math.pi;
      }
      while (aProd - aLab < -math.pi) {
        aProd += 2 * math.pi;
      }
      final double dir = aProd >= aLab ? 1 : -1;
      final double aStart = aLab - dir * 0.75;
      final List<Offset> path = [
        for (int k = 0; k <= 24; k++) on(aStart + (aLab - aStart) * k / 24, lab.orbit + 130 * math.pow(1 - k / 24, 1.4)),
        for (int k = 1; k <= 40; k++) on(aLab + (aProd - aLab) * k / 40, lab.orbit + (prod.orbit - lab.orbit) * (k / 40) + 26 * math.sin(math.pi * k / 40)),
      ];
      final Offset start = path.first;
      canvas.drawPath(dashPath(polylinePath(path), 7, 6), boardStroke(LivePalette.sea.withValues(alpha: 0.75), 2.2));
      final int riding = EstateData.prs.length;
      for (int i = 0; i < riding.clamp(0, 6); i++) {
        final Offset q = pointAlong(path, fract(i / riding + t * 0.06));
        canvas.drawCircle(q, 5.5, Paint()..color = LivePalette.sea);
        canvas.drawCircle(q, 5.5, boardStroke(LivePalette.white, 2));
      }
      canvas.drawCircle(start, 9, Paint()..color = LivePalette.white);
      canvas.drawCircle(start, 9, boardStroke(LivePalette.sea, 2));
      // the label sits on the outer side of the point, away from the planets
      final bool left = start.dx < c.dx;
      final Offset side = Offset(left ? -16 : 16, 0);
      final TextAlign align = left ? TextAlign.right : TextAlign.left;
      labels.draw(canvas, start + side, 'feature branch', size: 12, weight: FontWeight.w600, mono: false, color: LivePalette.sea, align: align, halo: LivePalette.white);
      labels.draw(canvas, start + side + const Offset(0, 15), riding == 0 ? 'no pull request riding' : '$riding pull request${riding == 1 ? '' : 's'} riding', size: 9.5, color: LivePalette.muted, align: align, halo: LivePalette.white);
      labels.draw(canvas, lab.at - Offset(0, lab.size + (team == lab.team.name ? 36 : 12)), 'development → lab', size: 9.5, color: LivePalette.sea, align: TextAlign.center, halo: LivePalette.white);
      labels.draw(canvas, prod.at - Offset(0, prod.size + (team == prod.team.name ? 36 : 12)), 'main → prod', size: 9.5, color: LivePalette.sea, align: TextAlign.center, halo: LivePalette.white);
    }

    // the planets
    for (final p in sky.planets) {
      final bool selected = p.team.name == team, lit = selected || p.team.name == hover;
      canvas.drawCircle(p.at, p.size, Paint()..color = LivePalette.white);
      canvas.drawPath(_wedge(p.at, p.size - 3, p.share), Paint()..color = LivePalette.ink.withValues(alpha: 0.85));
      canvas.drawCircle(p.at, p.size, boardStroke(LivePalette.ink, lit ? 2.2 : 1.6));
      // a tick outside the rim for each workload made by hand
      for (int k = 0; k < p.team.byHand; k++) {
        final double a = -math.pi / 2 + (k + 0.5) * 2 * math.pi / math.max(p.team.of, 1);
        canvas.drawLine(p.at + Offset.fromDirection(a, p.size + 3), p.at + Offset.fromDirection(a, p.size + 9), boardStroke(LivePalette.ink, 1.6));
      }
      if (selected) canvas.drawCircle(p.at, p.size + (team == p.team.name ? 30 : 7), boardStroke(LivePalette.ink.withValues(alpha: 0.25), 1));
      // below the moons when they show
      final double below = p.size + (selected ? 38 : 18);
      labels.draw(canvas, p.at + Offset(0, below), p.team.name, size: 12.5, weight: FontWeight.w600, mono: false, align: TextAlign.center, halo: LivePalette.white);
      labels.draw(canvas, p.at + Offset(0, below + 14), '${p.team.road} of ${p.team.of} on the road', size: 9.5, color: LivePalette.muted, align: TextAlign.center, halo: LivePalette.white);
    }

    // the selected team's workloads as moons: filled on the road, hollow off it, dashed by hand
    for (final (s, at) in sky.moons(team)) {
      final bool picked = s.id == service || s.id == hover;
      if (s.onRoad) {
        canvas.drawCircle(at, 5, Paint()..color = LivePalette.ink);
      } else {
        canvas.drawCircle(at, 5, Paint()..color = LivePalette.white);
        final Path ring = Path()..addOval(Rect.fromCircle(center: at, radius: 5));
        canvas.drawPath(s.template == null ? dashPath(ring, 2, 2) : ring, boardStroke(LivePalette.ink, 1.4));
      }
      if (picked) canvas.drawCircle(at, 9, boardStroke(LivePalette.ink, 1.6));
    }
  }

  @override
  bool shouldRepaint(_OrbitsPainter old) => true;
}

/// Beside the orbits: the road as a whole, a team, or one workload's scorecard.
class _PlatformPane extends StatelessWidget {
  const _PlatformPane();

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final PlatformService? s = state.pteam == null ? EstateData.platformServices.where((x) => x.id == state.psel).firstOrNull : null;
    final Team? team = state.pteam == null ? null : EstateData.teams.where((t) => t.name == state.pteam).firstOrNull;
    return Material(
      type: MaterialType.transparency,
      child: s != null
          ? _ServiceDetail(s: s)
          : team != null
              ? _TeamDetail(team: team)
              : const _Overview(),
    );
  }
}

Widget _overline(String text) => Text(text, style: GoogleFonts.ibmPlexMono(fontSize: 11, letterSpacing: 0.9, color: LivePalette.muted));
Widget _caption(String text) => Padding(padding: const EdgeInsets.only(top: 18, bottom: 6), child: _overline(text));
Widget _headline(String text) => Text(text, style: GoogleFonts.newsreader(fontSize: 30, height: 1.18, fontWeight: FontWeight.w500, letterSpacing: -0.3, color: LivePalette.ink));
Widget _body(String text, {Color color = LivePalette.inkSoft}) => Text(text, style: GoogleFonts.archivo(fontSize: 14, height: 1.42, color: color));

Widget _stat(String caption, String value, {bool warn = false}) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 2,
        children: [
          Text(caption, style: GoogleFonts.ibmPlexMono(fontSize: 10, letterSpacing: 0.8, color: LivePalette.muted)),
          Text(value, style: GoogleFonts.archivo(fontSize: 22, fontWeight: FontWeight.w600, color: warn ? LivePalette.brassDeep : LivePalette.ink)),
        ],
      ),
    );

class _PaneTop extends StatelessWidget {
  const _PaneTop({this.onBack, required this.overline});
  final VoidCallback? onBack;
  final String overline;

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    return Row(
      children: [
        if (onBack != null) IconButton(tooltip: 'Back', visualDensity: VisualDensity.compact, onPressed: onBack, icon: const Icon(Icons.arrow_back, size: 20)),
        Expanded(child: _overline(overline)),
        IconButton(tooltip: 'Close the pane (the orbits take the width)', visualDensity: VisualDensity.compact, onPressed: state.togglePane, icon: const Icon(Icons.keyboard_double_arrow_right, size: 20)),
      ],
    );
  }
}

class _Overview extends StatelessWidget {
  const _Overview();

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final List<PlatformService> services = EstateData.platformServices;
    final int road = services.where((s) => s.onRoad).length;
    final List<Team> teams = [...EstateData.teams]..sort((a, b) {
        final double fa = a.of == 0 ? 0 : a.road / a.of, fb = b.of == 0 ? 0 : b.road / b.of;
        return fb.compareTo(fa) != 0 ? fb.compareTo(fa) : a.name.compareTo(b.name);
      });
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
      children: [
        _PaneTop(overline: 'PLATFORM · ${teams.length} NAMESPACES · ${services.length} WORKLOADS'),
        _headline('$road of ${services.length} workloads ride the paved road.'),
        const SizedBox(height: 10),
        _body('The road: managed in quantlay-infra, the image pinned by digest, non-root, probes, memory limits, a network policy. A team orbits closer the more of it it rides.'),
        const SizedBox(height: 12),
        for (final t in teams)
          InkWell(
            borderRadius: BorderRadius.circular(EstateShape.control),
            onTap: () => state.selectTeam(t.name),
            child: Container(
              height: 38,
              decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: LivePalette.hair))),
              child: Row(
                spacing: 10,
                children: [
                  SizedBox(width: 118, child: Text(t.name, overflow: TextOverflow.ellipsis, style: GoogleFonts.archivo(fontSize: 13.5, fontWeight: FontWeight.w600, color: LivePalette.ink))),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(EstateShape.bar),
                      child: LinearProgressIndicator(value: t.of == 0 ? 0 : t.road / t.of, minHeight: 4, color: LivePalette.ink, backgroundColor: LivePalette.hair),
                    ),
                  ),
                  SizedBox(width: 34, child: Text('${t.road}/${t.of}', textAlign: TextAlign.right, style: GoogleFonts.ibmPlexMono(fontSize: 12, color: LivePalette.ink))),
                  SizedBox(
                    width: 74,
                    child: t.byHand == 0
                        ? null
                        : Container(
                            height: 22,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(color: LivePalette.quiet, borderRadius: BorderRadius.circular(EstateShape.tag)),
                            child: Text('${t.byHand} by hand', style: GoogleFonts.archivo(fontSize: 11, color: LivePalette.ink)),
                          ),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 10),
        Text('By hand = created outside quantlay-infra; nothing in git describes it.', style: GoogleFonts.archivo(fontSize: 12, height: 1.4, color: LivePalette.muted)),
        if (EstateData.policies.isNotEmpty) ...[
          _caption('POLICIES · AS CODE · ${EstateData.policies.length}'),
          for (final p in EstateData.policies.take(8))
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              visualDensity: VisualDensity.compact,
              title: Text(p.name, style: GoogleFonts.archivo(fontSize: 13.5, fontWeight: FontWeight.w600, color: LivePalette.ink)),
              subtitle: Text([p.status, ...p.decisions].where((x) => x.isNotEmpty).join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: GoogleFonts.archivo(fontSize: 12, color: LivePalette.muted)),
              onTap: () => state.openPolicy(p),
            ),
        ],
      ],
    );
  }
}

class _TeamDetail extends StatelessWidget {
  const _TeamDetail({required this.team});
  final Team team;

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final List<PlatformService> services = [for (final s in EstateData.platformServices) if (s.team == team.name) s]..sort((a, b) => (a.onRoad ? 1 : 0).compareTo(b.onRoad ? 1 : 0));
    final int notReady = services.where((s) => s.escape != null || (s.ready ?? 0) < (s.wanted ?? 0)).length;
    final int restarts = services.fold(0, (n, s) => n + (s.restarts ?? 0));
    final double memory = services.fold(0.0, (n, s) => n + (s.memoryGb ?? 0));
    final bool well = _Sky.wellSpaces.contains(team.name);
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 24, 20),
      children: [
        _PaneTop(onBack: state.clearPlatformSelection, overline: well ? 'NAMESPACE · SHARED SERVICE' : 'NAMESPACE · IN ORBIT'),
        Padding(
          padding: const EdgeInsets.only(left: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _headline(team.name),
              const SizedBox(height: 6),
              _body('${team.of} workload${team.of == 1 ? '' : 's'} · ${team.road} on the paved road'),
              _body(team.byHand == 0 ? 'Everything here is managed in quantlay-infra.' : '${team.byHand} created outside quantlay-infra.', color: team.byHand == 0 ? LivePalette.inkSoft : LivePalette.brassDeep),
              const SizedBox(height: 14),
              Row(
                children: [
                  _stat('ON THE ROAD', team.of == 0 ? '—' : '${(team.road / team.of * 100).round()} %'),
                  _stat('NOT READY', '$notReady', warn: notReady > 0),
                  _stat('RESTARTS', '$restarts', warn: restarts > 5),
                  _stat('MEMORY', memory == 0 ? '—' : '${memory.toStringAsFixed(1)} GB'),
                ],
              ),
              _caption('WORKLOADS · OFF THE ROAD FIRST'),
              for (final s in services)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  leading: Icon(s.onRoad ? Icons.check_circle : s.template == null ? Icons.edit_outlined : Icons.radio_button_unchecked, color: LivePalette.ink, size: 22),
                  title: Text(s.name, style: GoogleFonts.archivo(fontSize: 14, fontWeight: FontWeight.w600, color: LivePalette.ink)),
                  subtitle: Text(
                    '${s.kind ?? 'workload'} · ${s.ready ?? 0}/${s.wanted ?? 0} ready · ${s.checks.where((c) => c.$2).length}/${s.checks.length} on the road${s.template == null ? ' · by hand' : ''}',
                    style: GoogleFonts.archivo(fontSize: 12, color: LivePalette.muted),
                  ),
                  trailing: const Icon(Icons.chevron_right, color: LivePalette.muted),
                  onTap: () => state.selectPlatformService(s.id),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ServiceDetail extends StatelessWidget {
  const _ServiceDetail({required this.s});
  final PlatformService s;

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final int score = s.checks.where((c) => c.$2).length;
    final List<String> fixes = [
      if (s.template == null) 'Bring into quantlay-infra',
      if (s.pinned == false) 'Pin the image by digest',
      if (s.checks.any((c) => (c.$1 == 'Memory limits set' || c.$1 == 'Probes defined' || c.$1 == 'Runs as non-root') && !c.$2)) 'Add limits, probes and non-root',
      if (s.checks.any((c) => c.$1 == 'Network policy in namespace' && !c.$2)) 'Add a network policy to ${s.team}',
    ];
    final bool notReady = s.escape != null || (s.ready ?? 0) < (s.wanted ?? 0);
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 24, 20),
      children: [
        _PaneTop(onBack: () => state.selectTeam(s.team), overline: '${(s.kind ?? 'workload').toUpperCase()} · ${s.team.toUpperCase()}'),
        Padding(
          padding: const EdgeInsets.only(left: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _headline(s.name),
              const SizedBox(height: 6),
              _body(s.template == null ? 'Created outside quantlay-infra. Nothing in git describes it.' : 'Managed in quantlay-infra · ${s.pinned == true ? 'image pinned by digest' : 'image not pinned'}', color: s.template == null ? LivePalette.brassDeep : LivePalette.inkSoft),
              _body(s.escape != null ? 'Not ready: ${s.escape}.' : '${s.ready ?? 0}/${s.wanted ?? 0} ready · ${s.restarts ?? 0} restart${(s.restarts ?? 0) == 1 ? '' : 's'}'),
              if (s.image != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(s.image!, maxLines: 2, overflow: TextOverflow.ellipsis, style: GoogleFonts.ibmPlexMono(fontSize: 11, color: LivePalette.muted))),
              const SizedBox(height: 14),
              Row(
                children: [
                  _stat('READY', '${s.ready ?? 0}/${s.wanted ?? 0}', warn: notReady),
                  _stat('REVISIONS', '${s.revisions ?? 0}'),
                  _stat('RESTARTS', '${s.restarts ?? 0}', warn: (s.restarts ?? 0) > 5),
                  _stat('MEMORY', (s.memoryGb ?? 0) == 0 ? '—' : '${s.memoryGb!.toStringAsFixed(1)} GB', warn: (s.memoryGb ?? 0) == 0),
                ],
              ),
              _caption('SCORECARD · $score OF ${s.checks.length} ON THE ROAD'),
              for (final (check, ok) in s.checks)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    spacing: 10,
                    children: [
                      Icon(ok ? Icons.check : Icons.close, size: 18, color: ok ? LivePalette.ink : LivePalette.brassDeep),
                      Expanded(child: Text(check, style: GoogleFonts.archivo(fontSize: 13.5, color: ok ? LivePalette.ink : LivePalette.brassDeep))),
                    ],
                  ),
                ),
              _caption('CHANGED BY HAND · DRIFT'),
              if (s.drift.isEmpty)
                _body('Nothing outside quantlay-infra.')
              else
                for (final d in s.drift) _body('✎ $d', color: LivePalette.brassDeep),
              _caption('FIXES · EACH ONE A PULL REQUEST'),
              if (fixes.isEmpty)
                _body('Nothing to fix: this workload rides the paved road.')
              else ...[
                for (final f in fixes) Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: _body('· $f', color: LivePalette.ink)),
                const SizedBox(height: 6),
                Text('Each fix becomes a pull request to quantlay-infra once the operator lands.', style: GoogleFonts.archivo(fontSize: 12, color: LivePalette.muted)),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
