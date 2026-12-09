import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/estate_theme.dart';
import '../console_state.dart';
import '../frame/live_frame.dart';
import '../live/board.dart';
import '../live/geometry.dart';
import '../live/glyph.dart';
import '../live/palette.dart';
import '../live/zoomable_board.dart';
import '../model/estate_data.dart';
import '../overlays/table_view.dart';

/// The Agents destination: the crew drawn as a council inside its harness (dashed: it
/// orchestrates, it never does the work). The watcher fills as it reads on its tick and flashes
/// when the read commits; its reads fan out to what it may touch. The roles wait as dashed pills
/// until they are scheduled; every proposal ends at you. Under the harness: the tools the crew may
/// touch, and the ledger of runs by the half hour.
class AgentsLive extends StatelessWidget {
  const AgentsLive({super.key, required this.supportingWidth});
  final double supportingWidth;

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final bool table = state.showAs == ShowAs.list;
    final List<Agent> agents = EstateData.agents;
    final int running = agents.where((a) => a.rph > 0 && !a.stopped).length;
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
                    '${agents.length} agent${agents.length == 1 ? '' : 's'} · $running running · ${agents.where((a) => a.status == 'NOT SCHEDULED').length} not scheduled',
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.archivo(fontSize: 16, fontWeight: FontWeight.w600, color: LivePalette.ink),
                  ),
                ),
                const Spacer(),
                SegmentedButton<ShowAs>(
                  segments: const [ButtonSegment(value: ShowAs.map, label: Text('Crew')), ButtonSegment(value: ShowAs.list, label: Text('Table'))],
                  selected: {state.showAs},
                  onSelectionChanged: (s) => state.setShowAs(s.first),
                ),
                if (!state.paneOpen)
                  const PaneButton(),
              ],
            ),
            const SizedBox(height: 8),
            if (table)
              const Expanded(child: TableView())
            else ...[
              const Expanded(child: _Council()),
              const SizedBox(height: 10),
              const _Tools(),
              const SizedBox(height: 10),
              const _Ledger(),
            ],
          ],
        ),
      ),
      supporting: const _AgentsPane(),
      supportingWidth: supportingWidth,
      open: state.paneOpen,
    );
  }
}

/// The council's layout on its board.
class _Crew {
  _Crew(this.height) {
    final List<Agent> agents = EstateData.agents;
    watcher = agents.where((a) => a.rph > 0).firstOrNull ?? agents.firstOrNull;
    roles = [for (final a in agents) if (a != watcher) a];
    final double top = 112, bottom = height - 40;
    watcherAt = Offset(290, (top + bottom) / 2);
    youAt = Offset(860, (top + bottom) / 2);
    final int n = roles.length + 1;
    final double pitch = math.min(92, (bottom - top) / math.max(1, n));
    final double first = (top + bottom) / 2 - pitch * (n - 1) / 2;
    roleAt = [for (int i = 0; i < roles.length; i++) Offset(560, first + pitch * i)];
    analystAt = Offset(560, first + pitch * roles.length);
    // what the watcher reads: its read scopes, on an arc to its left
    reads = [for (final s in watcher?.scopes ?? const <String>[]) if (s.endsWith(':read')) s.split(':').first].take(8).toList();
    readAt = [
      for (int i = 0; i < reads.length; i++)
        watcherAt + Offset.fromDirection(math.pi * (0.62 + 0.76 * (reads.length == 1 ? 0.5 : i / (reads.length - 1))), 140),
    ];
  }

  final double height;
  Agent? watcher;
  List<Agent> roles = const [];
  late final Offset watcherAt, youAt, analystAt;
  late final List<Offset> roleAt;
  List<String> reads = const [];
  List<Offset> readAt = const [];

  /// What a role does, from the crew's members.
  static String verbOf(String id) {
    for (final c in EstateData.crews) {
      for (final m in c.members) {
        if (m.$1 == id) return m.$2;
      }
    }
    return 'proposes';
  }

  String? hit(Offset b) {
    final Agent? w = watcher;
    if (w != null && (b - watcherAt).distance < 52) return w.id;
    for (final (i, a) in roles.indexed) {
      if ((b - roleAt[i]).dx.abs() < 72 && (b - roleAt[i]).dy.abs() < 26) return a.id;
    }
    return null;
  }
}

class _Council extends StatefulWidget {
  const _Council();

  @override
  State<_Council> createState() => _CouncilState();
}

class _CouncilState extends State<_Council> with SingleTickerProviderStateMixin {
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

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    return LayoutBuilder(builder: (context, c) {
      // the council is a board in the Estate map's viewport: pointers arrive in board units
      final double h = BoardFit.heightFor(ZoomableBoard.room(context, c), min: 520, max: 760);
      final Size board = Size(1000, h);
      final _Crew crew = _Crew(h);
      final BoardFit fit = BoardFit(board, h);
      return ZoomableBoard(
        board: board,
        child: MouseRegion(
          cursor: _hover == null ? MouseCursor.defer : SystemMouseCursors.click,
          onHover: (e) {
            final String? id = crew.hit(fit.toBoard(e.localPosition));
            if (id != _hover) setState(() => _hover = id);
          },
          onExit: (_) => setState(() => _hover = null),
          child: GestureDetector(
            onTapUp: (e) {
              final String? id = crew.hit(fit.toBoard(e.localPosition));
              if (id == null) return;
              state.selectAgent(id);
              if (!state.paneOpen) state.togglePane();
            },
            child: ValueListenableBuilder<double>(
              valueListenable: _t,
              builder: (context, t, _) => CustomPaint(size: board, painter: _CouncilPainter(crew: crew, fit: fit, t: _reduce ? 3.2 : t, selected: state.asel, hover: _hover, labels: _labels, stopped: state.stopped)),
            ),
          ),
        ),
      );
    });
  }
}

class _CouncilPainter extends CustomPainter {
  _CouncilPainter({required this.crew, required this.fit, required this.t, required this.selected, required this.hover, required this.labels, required this.stopped});
  final _Crew crew;
  final BoardFit fit;
  final double t;
  final String selected;
  final String? hover;
  final BoardLabels labels;
  final Set<String> stopped;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    fit.apply(canvas);
    _paint(canvas);
    canvas.restore();
  }

  RRect _pill(Offset c, double w, double h) => RRect.fromRectAndRadius(Rect.fromCenter(center: c, width: w, height: h), Radius.circular(h / 2));

  void _paint(Canvas canvas) {
    final Crew? council = EstateData.crews.firstOrNull;
    // the harness: dashed, it orchestrates and never does the work
    final RRect harness = RRect.fromRectAndRadius(Rect.fromLTRB(32, 28, 968, crew.height - 12), const Radius.circular(EstateShape.card));
    canvas.drawRRect(harness, Paint()..color = LivePalette.paper);
    canvas.drawPath(dashPath(Path()..addRRect(harness), 7, 6), boardStroke(LivePalette.ink.withValues(alpha: 0.8), 1.3));
    labels.draw(canvas, const Offset(56, 56), 'HARNESS · ${council?.id ?? 'agents'}${council == null ? '' : ' · ${council.arch}'}', size: 10.5, spacing: 1.2, weight: FontWeight.w500);
    if (council != null) labels.draw(canvas, const Offset(56, 76), council.why, size: 13, mono: false, color: LivePalette.inkSoft);

    final Agent? w = crew.watcher;
    final Offset wc = crew.watcherAt;
    const double wr = 46;
    // one tick per run: 360 an hour is one every ten seconds; it fills while reading and
    // flashes when the read commits
    final bool held = w == null || w.rph == 0 || stopped.contains(w.id) || w.stopped;
    final double period = w == null || w.rph == 0 ? 10 : 3600 / w.rph;
    final double tick = held ? 0 : fract(t / period);
    final double fill = tick < 0.8 ? tick / 0.8 : 1, flash = tick >= 0.8 ? 1 - (tick - 0.8) / 0.2 : 0;

    // its reads fan out to what it may touch
    for (final (i, name) in crew.reads.indexed) {
      final Offset at = crew.readAt[i];
      final List<Offset> line = [onCircle(wc, at, wr + 6), onCircle(at, wc, 14)];
      canvas.drawPath(dashPath(polylinePath(line), 1, 3.5), boardStroke(LivePalette.ink.withValues(alpha: 0.3), 1));
      if (!held && tick < 0.8) {
        final double g = fract(tick * 3 + i * 0.25), f = g < 0.5 ? g * 2 : 2 - g * 2;
        final Offset q = pointAlong(line, f);
        canvas.drawCircle(q, 2, Paint()..color = g < 0.5 ? LivePalette.ink : LivePalette.white);
        if (g >= 0.5) canvas.drawCircle(q, 2, boardStroke(LivePalette.ink, 1));
      }
      canvas.drawCircle(at, 12, Paint()..color = LivePalette.white);
      canvas.drawCircle(at, 12, boardStroke(LivePalette.ink.withValues(alpha: 0.55), 1.2));
      canvas.drawPath(iconAt(_kindOf(name), at, 7), boardStroke(LivePalette.ink.withValues(alpha: 0.6), 1.1));
      labels.draw(canvas, at + Offset(at.dx < wc.dx - 40 ? -18 : 0, at.dx < wc.dx - 40 ? 0 : 22), name, size: 9.5, color: LivePalette.muted, align: at.dx < wc.dx - 40 ? TextAlign.right : TextAlign.center, halo: LivePalette.paper);
    }

    // the roles: frozen until scheduled; their proposals all run to you
    for (final (i, a) in crew.roles.indexed) {
      final Offset at = crew.roleAt[i];
      final bool waiting = a.status == 'NOT SCHEDULED' || a.rph == 0, off = a.stopped || stopped.contains(a.id);
      canvas.drawPath(polylinePath([wc + const Offset(wr + 6, 0), at - const Offset(72, 0)]), boardStroke(LivePalette.ink.withValues(alpha: 0.2), 1.1));
      canvas.drawPath(polylinePath([at + const Offset(72, 0), crew.youAt - const Offset(42, 0)]), boardStroke(LivePalette.ink.withValues(alpha: 0.2), 1.1));
      final RRect pill = _pill(at, 144, 46);
      canvas.drawRRect(pill, Paint()..color = waiting ? LivePalette.paper : LivePalette.white);
      final Paint edge = boardStroke(off ? LivePalette.ember : waiting ? LivePalette.muted : LivePalette.ink, a.id == selected || a.id == hover ? 2.2 : 1.3);
      canvas.drawPath(waiting ? dashPath(Path()..addRRect(pill), 4, 3) : (Path()..addRRect(pill)), edge);
      labels.draw(canvas, at - const Offset(0, 7), a.id, size: 13, weight: FontWeight.w600, mono: false, color: waiting ? LivePalette.inkSoft : LivePalette.ink, align: TextAlign.center);
      labels.draw(canvas, at + const Offset(0, 9), '${_Crew.verbOf(a.id)} · ${off ? 'stopped' : waiting ? 'not scheduled' : '${a.rph}/h'}', size: 9, color: off ? LivePalette.emberDeep : LivePalette.muted, align: TextAlign.center);
    }

    // the analyst the console runs: reads by itself on alerts; its model is proposed
    final double breathe = 0.5 + 0.5 * math.sin(t * 1.6);
    final Offset an = crew.analystAt;
    canvas.drawPath(dashPath(polylinePath([wc + const Offset(30, 34), an - const Offset(104, 0)]), 4, 4), boardStroke(LivePalette.sea.withValues(alpha: 0.6), 1.3));
    canvas.drawPath(dashPath(polylinePath([an + const Offset(104, 0), crew.youAt - const Offset(40, -20)]), 4, 4), boardStroke(LivePalette.sea.withValues(alpha: 0.6), 1.3));
    final RRect ap = _pill(an, 206 + breathe * 6, 48 + breathe * 2);
    canvas.drawRRect(ap, Paint()..color = LivePalette.seaContainer);
    canvas.drawPath(dashPath(Path()..addRRect(ap), 5, 4), boardStroke(LivePalette.sea, 1.6));
    labels.draw(canvas, an - const Offset(0, 7), 'analyst', size: 13, weight: FontWeight.w600, mono: false, color: LivePalette.onSeaContainer, align: TextAlign.center);
    labels.draw(canvas, an + const Offset(0, 9), 'reads on alerts · model proposed', size: 9, color: LivePalette.onSeaContainer, align: TextAlign.center);

    // the watcher
    if (w != null) {
      if (flash > 0) canvas.drawCircle(wc, wr + 12 + flash * 10, boardStroke(LivePalette.ink.withValues(alpha: 0.5 * flash), 2));
      canvas.drawCircle(wc, wr, Paint()..color = LivePalette.white);
      canvas.save();
      canvas.clipPath(Path()..addOval(Rect.fromCircle(center: wc, radius: wr - 4)));
      canvas.drawRect(Rect.fromLTRB(wc.dx - wr, wc.dy + wr - 4 - (2 * wr - 8) * fill, wc.dx + wr, wc.dy + wr), Paint()..color = LivePalette.ink.withValues(alpha: 0.16));
      canvas.restore();
      canvas.drawCircle(wc, wr, boardStroke(w.id == selected || w.id == hover ? LivePalette.ink : LivePalette.ink, w.id == selected ? 3 : 2));
      // an eye: it reads
      final Path eye = Path()
        ..moveTo(wc.dx - 18, wc.dy)
        ..cubicTo(wc.dx - 8, wc.dy - 12, wc.dx + 8, wc.dy - 12, wc.dx + 18, wc.dy)
        ..cubicTo(wc.dx + 8, wc.dy + 12, wc.dx - 8, wc.dy + 12, wc.dx - 18, wc.dy)
        ..close()
        ..addOval(Rect.fromCircle(center: wc, radius: 5));
      canvas.drawPath(eye, boardStroke(LivePalette.ink, 1.8));
      labels.draw(canvas, wc + const Offset(0, wr + 22), w.id, size: 15, weight: FontWeight.w600, mono: false, align: TextAlign.center, halo: LivePalette.paper);
      labels.draw(canvas, wc + const Offset(0, wr + 38), held ? (w.stopped ? 'stopped' : 'holding') : '${w.steps} reads · every ${period.round()} s', size: 10, color: LivePalette.muted, align: TextAlign.center, halo: LivePalette.paper);
      labels.draw(canvas, wc - const Offset(0, wr + 14), held ? 'held' : tick < 0.8 ? 'reading…' : 'commit', size: 10, weight: tick < 0.8 ? FontWeight.w400 : FontWeight.w500, color: tick < 0.8 ? LivePalette.muted : LivePalette.ink, align: TextAlign.center, halo: LivePalette.paper);
    }

    // you: every proposal ends here
    final Offset y = crew.youAt;
    final int asks = EstateData.current.asks.where((a) => a.pending).length;
    canvas.drawCircle(y, 40, Paint()..color = LivePalette.white);
    canvas.drawCircle(y, 40, boardStroke(LivePalette.ink, 2));
    canvas.drawCircle(y - const Offset(0, 10), 9, boardStroke(LivePalette.ink, 1.8));
    canvas.drawPath(Path()..moveTo(y.dx - 18, y.dy + 22)..cubicTo(y.dx - 18, y.dy + 6, y.dx + 18, y.dy + 6, y.dx + 18, y.dy + 22), boardStroke(LivePalette.ink, 1.8));
    if (asks > 0) {
      canvas.drawCircle(y + const Offset(28, -28), 11, Paint()..color = LivePalette.ember);
      labels.draw(canvas, y + const Offset(28, -28), '$asks', size: 11, weight: FontWeight.w500, color: LivePalette.white, align: TextAlign.center);
    }
    labels.draw(canvas, y + const Offset(0, 62), 'you', size: 15, weight: FontWeight.w600, mono: false, align: TextAlign.center, halo: LivePalette.paper);
    labels.draw(canvas, y + const Offset(0, 78), asks == 0 ? 'decide · nothing waits' : 'decide · $asks waiting', size: 10, color: asks == 0 ? LivePalette.muted : LivePalette.emberDeep, align: TextAlign.center, halo: LivePalette.paper);
  }

  static GlyphKind _kindOf(String tool) => switch (tool) {
        'k3s' || 'metrics-server' => GlyphKind.orchestrator,
        'prometheus' => GlyphKind.watcher,
        'cloudflare' || 'cloudflared' => GlyphKind.tunnel,
        'mirror' => GlyphKind.store,
        'vllm' => GlyphKind.engine,
        'dagster' => GlyphKind.orchestrator,
        'garage' => GlyphKind.store,
        _ => GlyphKind.lookup,
      };

  @override
  bool shouldRepaint(_CouncilPainter old) => true;
}

/// What the crew may touch: MCP servers, models, and the services it reads; the runbook acts.
class _Tools extends StatelessWidget {
  const _Tools();

  @override
  Widget build(BuildContext context) {
    final List<(String, String)> tools = EstateData.agentTools;
    if (tools.isEmpty) return const SizedBox.shrink();
    // Center(widthFactor: 1) keeps a chip as wide as its label inside the Wrap
    Widget chip(String label, {Color bg = LivePalette.white, Color fg = LivePalette.ink, bool outline = false}) => Container(
          height: 26,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(EstateShape.control), border: outline ? Border.all(color: LivePalette.outline) : null),
          child: Center(widthFactor: 1, child: Text(label, style: GoogleFonts.archivo(fontSize: 12, color: fg))),
        );
    Widget group(String name, Iterable<Widget> chips) => Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 58, child: Padding(padding: const EdgeInsets.only(top: 5), child: Text(name, style: GoogleFonts.archivo(fontSize: 12, color: LivePalette.muted)))),
            Expanded(child: Wrap(spacing: 6, runSpacing: 6, children: [...chips])),
          ],
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        Text('WHAT THE CREW CAN TOUCH · ${tools.length} TOOLS', style: GoogleFonts.ibmPlexMono(fontSize: 11, letterSpacing: 0.9, color: LivePalette.muted)),
        group('MCP', [for (final t in tools) if (t.$2 == 'mcp') chip(t.$1, outline: true)]),
        group('Models', [for (final t in tools) if (t.$2 == 'model') chip(t.$1, bg: LivePalette.seaSoft, fg: LivePalette.onSeaContainer)]),
        group('Reads', [
          for (final t in tools)
            if (t.$2 != 'mcp' && t.$2 != 'model') t.$1 == 'runbook' ? chip('runbook · acts', bg: LivePalette.emberContainer, fg: LivePalette.emberDeep) : chip(t.$1, bg: LivePalette.quiet),
        ]),
      ],
    );
  }
}

/// The ledger: the crew's runs by the half hour across the day, failures in the error role.
class _Ledger extends StatelessWidget {
  const _Ledger();

  @override
  Widget build(BuildContext context) {
    final List<RunBin> bins = EstateData.agentRuns;
    final int runs = bins.fold(0, (n, b) => n + b.runs), failed = bins.fold(0, (n, b) => n + b.failed);
    final int most = bins.fold(1, (n, b) => math.max(n, b.runs));
    return Container(
      height: 72,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
      decoration: BoxDecoration(color: LivePalette.low, borderRadius: BorderRadius.circular(EstateShape.card)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('LEDGER · EVERY HALF HOUR · ${countWords(runs)} RUNS · $failed FAILED IN ${bins.length ~/ 2} H', maxLines: 1, overflow: TextOverflow.ellipsis, style: GoogleFonts.ibmPlexMono(fontSize: 10.5, letterSpacing: 0.8, color: LivePalette.muted)),
          const SizedBox(height: 6),
          Expanded(
            child: bins.isEmpty
                ? Text('No runs read.', style: GoogleFonts.archivo(fontSize: 12, color: LivePalette.muted))
                // the bars take the height there is, the busiest half hour reaching the top
                : LayoutBuilder(
                    builder: (context, c) => Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      spacing: 3,
                      children: [
                        for (final b in bins)
                          Expanded(
                            child: Tooltip(
                              message: '${clockWords(b.at)} · ${b.runs} runs${b.failed > 0 ? ' · ${b.failed} failed' : ''}',
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  if (b.failed > 0) Container(height: math.max(2, c.maxHeight * b.failed / most), decoration: BoxDecoration(color: LivePalette.ember, borderRadius: BorderRadius.circular(EstateShape.bar))),
                                  Container(height: b.runs == 0 ? 2 : math.max(3, c.maxHeight * (b.runs - b.failed) / most), decoration: BoxDecoration(color: b.runs == 0 ? LivePalette.hair : LivePalette.ink.withValues(alpha: 0.75), borderRadius: BorderRadius.circular(EstateShape.bar))),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// Beside the council: the crew and its agents, or one agent.
class _AgentsPane extends StatelessWidget {
  const _AgentsPane();

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final Agent? a = EstateData.agents.where((x) => x.id == state.asel).firstOrNull;
    return Material(type: MaterialType.transparency, child: a == null ? const _CrewOverview() : _AgentDetail(a: a));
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
          Text(value, style: GoogleFonts.archivo(fontSize: 22, fontWeight: FontWeight.w600, color: warn ? LivePalette.emberDeep : LivePalette.ink)),
        ],
      ),
    );

class _CrewOverview extends StatelessWidget {
  const _CrewOverview();

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final List<Agent> agents = EstateData.agents;
    final Crew? crew = EstateData.crews.firstOrNull;
    final Agent? watcher = agents.where((a) => a.rph > 0).firstOrNull;
    final int asks = EstateData.current.asks.where((a) => a.pending).length;
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
      children: [
        Row(
          children: [
            Expanded(child: _overline('AGENTS · ${agents.length}${crew == null ? '' : ' · ${EstateData.crews.length} CREW · ${crew.arch}'}')),
            IconButton(tooltip: 'Close the pane', visualDensity: VisualDensity.compact, onPressed: state.togglePane, icon: const Icon(Icons.keyboard_double_arrow_right, size: 20)),
          ],
        ),
        _headline('${watcher == null ? 'No agent is reading.' : 'The ${watcher.id} reads.'} ${asks == 0 ? 'Nothing needs you.' : '$asks ask${asks == 1 ? '' : 's'} need${asks == 1 ? 's' : ''} you.'}'),
        const SizedBox(height: 10),
        _body('${crew?.why ?? 'Agents read and propose; you decide.'} A role fills only when its run commits to the ledger.'),
        const SizedBox(height: 12),
        for (final a in agents)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Container(width: 10, height: 10, decoration: BoxDecoration(shape: BoxShape.circle, color: a.rph > 0 && !a.stopped ? LivePalette.ink : Colors.transparent, border: Border.all(color: a.stopped ? LivePalette.ember : LivePalette.ink, width: 1.4))),
            title: Text(a.id, style: GoogleFonts.archivo(fontSize: 14.5, fontWeight: FontWeight.w600, color: LivePalette.ink)),
            subtitle: Text('${_Crew.verbOf(a.id)} · ${a.model}', maxLines: 1, overflow: TextOverflow.ellipsis, style: GoogleFonts.archivo(fontSize: 12, color: LivePalette.muted)),
            trailing: Text(a.status, style: GoogleFonts.ibmPlexMono(fontSize: 11, color: a.statusAccent ? LivePalette.emberDeep : LivePalette.ink)),
            onTap: () => state.selectAgent(a.id),
          ),
      ],
    );
  }
}

class _AgentDetail extends StatelessWidget {
  const _AgentDetail({required this.a});
  final Agent a;

  Future<void> _toggle(ConsoleState state, {required bool resume}) async {
    if (!a.live || state.api == null) {
      state.stopAgent(a.id);
      return;
    }
    try {
      await (resume ? state.api!.agentResume(a.id) : state.api!.agentStop(a.id));
      state.showToast(resume ? 'Resumed ${a.id} · audited' : 'Stopped ${a.id} · immediate, audited');
      await state.live?.poll();
    } catch (error) {
      state.showToast('Could not change ${a.id}: ${ConsoleState.errorWords(error)}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final bool stopped = a.stopped || state.stopped.contains(a.id);
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 24, 20),
      children: [
        Row(
          children: [
            IconButton(tooltip: 'Back to the crew', visualDensity: VisualDensity.compact, onPressed: () => state.selectAgent(''), icon: const Icon(Icons.arrow_back, size: 20)),
            Expanded(child: _overline('AGENT · ${a.kind}')),
            IconButton(tooltip: 'Close the pane', visualDensity: VisualDensity.compact, onPressed: state.togglePane, icon: const Icon(Icons.keyboard_double_arrow_right, size: 20)),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(left: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: _headline(a.id)),
                  Container(
                    height: 24,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: a.statusAccent || stopped ? LivePalette.emberContainer : LivePalette.quiet, borderRadius: BorderRadius.circular(EstateShape.tag)),
                    child: Text(stopped ? 'STOPPED' : a.status, style: GoogleFonts.ibmPlexMono(fontSize: 11, color: a.statusAccent || stopped ? LivePalette.emberDeep : LivePalette.ink)),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              _body('${a.mi} · ${a.model} · owner ${a.owner}'),
              const SizedBox(height: 14),
              Row(
                children: [
                  _stat('RUNS / HOUR', '${a.rph}'),
                  _stat('STEPS / RUN', '${a.steps}'),
                  _stat('FAILED', '${a.fail} %', warn: a.fail > 0),
                  _stat('TOKENS', a.tok == 0 ? '0' : '${a.tok.toStringAsFixed(1)}M'),
                ],
              ),
              if (a.note != null && a.note!.isNotEmpty) ...[const SizedBox(height: 12), _body(a.note!)],
              if (a.runSteps.isNotEmpty) ...[
                _caption('THE LAST RUN · ${a.runSteps.length} STEPS'),
                for (final (i, (step, ms, result)) in a.runSteps.indexed)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      spacing: 8,
                      children: [
                        SizedBox(width: 20, child: Text('${i + 1}', style: GoogleFonts.ibmPlexMono(fontSize: 11, color: LivePalette.muted))),
                        Expanded(child: Text(step, maxLines: 1, overflow: TextOverflow.ellipsis, style: GoogleFonts.ibmPlexMono(fontSize: 11.5, color: LivePalette.ink))),
                        Text('$ms ms', style: GoogleFonts.ibmPlexMono(fontSize: 11, color: LivePalette.muted)),
                        SizedBox(width: 44, child: Text(result, textAlign: TextAlign.right, style: GoogleFonts.ibmPlexMono(fontSize: 11, color: result == 'ok' || result == 'done' ? LivePalette.inkSoft : LivePalette.emberDeep))),
                      ],
                    ),
                  ),
              ],
              _caption('CAN USE · ${a.scopes.length}'),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final s in a.scopes)
                    Container(
                      height: 26,
                      padding: const EdgeInsets.symmetric(horizontal: 9),
                      decoration: BoxDecoration(
                        color: s.endsWith(':read') ? LivePalette.quiet : LivePalette.emberContainer,
                        borderRadius: BorderRadius.circular(EstateShape.control),
                      ),
                      child: Center(widthFactor: 1, child: Text(s, style: GoogleFonts.ibmPlexMono(fontSize: 11, color: s.endsWith(':read') ? LivePalette.ink : LivePalette.emberDeep))),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text('Reads only; every write is a pull request, an issue or an approved runbook step.', style: GoogleFonts.archivo(fontSize: 12, color: LivePalette.muted)),
              const SizedBox(height: 18),
              Row(
                spacing: 10,
                children: [
                  if (stopped)
                    FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: LivePalette.ink, foregroundColor: LivePalette.paper),
                      onPressed: () => _toggle(state, resume: true),
                      icon: const Icon(Icons.play_arrow),
                      label: const Text('Resume'),
                    )
                  else
                    FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: LivePalette.ember, foregroundColor: LivePalette.white),
                      onPressed: () => _toggle(state, resume: false),
                      icon: const Icon(Icons.stop),
                      label: const Text('Emergency stop'),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text('Stop and resume are immediate and audited.', style: GoogleFonts.archivo(fontSize: 12, color: LivePalette.muted)),
            ],
          ),
        ),
      ],
    );
  }
}
