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
import '../live/palette.dart';
import '../live/zoomable_board.dart';
import '../model/estate_data.dart';
import '../overlays/table_view.dart';

/// `HH:MMZ` for an epoch in seconds: the ML workspace keeps UTC.
String utcClock(num? at) {
  if (at == null) return '—';
  final DateTime t = DateTime.fromMillisecondsSinceEpoch((at * 1000).round(), isUtc: true);
  return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}Z';
}

/// A schedule's crons in words: `daily at 09:00`, `every 4 h from 03:00`, `7 times a day + Sun
/// 21:00`; a cron it cannot read stays as written.
String scheduleWords(MlSchedule s) {
  const List<String> days = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
  final List<String> daily = [], weekly = [], other = [];
  int perDay = 0;
  for (final c in s.cron) {
    final List<String> f = c.trim().split(RegExp(r'\s+'));
    final bool simple = f.length == 5 && f[2] == '*' && f[3] == '*' && RegExp(r'^\d+$').hasMatch(f[0]);
    if (!simple) {
      other.add(c);
      continue;
    }
    final String m = f[0].padLeft(2, '0');
    final RegExpMatch? step = RegExp(r'^(\d+)-(\d+)/(\d+)$').firstMatch(f[1]);
    if (f[4] == '*' && step != null) {
      final int a = int.parse(step[1]!), b = int.parse(step[2]!), n = int.parse(step[3]!);
      perDay += (b - a) ~/ n + 1;
      daily.add('every $n h from ${a.toString().padLeft(2, '0')}:$m');
    } else if (f[4] == '*' && RegExp(r'^[\d,]+$').hasMatch(f[1])) {
      final List<String> hours = f[1].split(',');
      perDay += hours.length;
      daily.add(hours.length == 1 ? 'daily at ${hours.first.padLeft(2, '0')}:$m' : 'at ${hours.map((h) => '${h.padLeft(2, '0')}:$m').join(', ')}');
    } else if (RegExp(r'^\d$').hasMatch(f[4]) && RegExp(r'^\d+$').hasMatch(f[1])) {
      weekly.add('${days[int.parse(f[4]) % 7]} ${f[1].padLeft(2, '0')}:$m');
    } else {
      other.add(c);
    }
  }
  final List<String> parts = [
    if (daily.length == 1) daily.first else if (daily.length > 1) '$perDay times a day',
    ...weekly,
    ...other,
  ];
  return parts.isEmpty ? '—' : parts.join(' + ');
}

/// `nflverse_ingest_on_update_times` → `nflverse ingest`.
String _pretty(String name) => name.split('_on_').first.replaceAll('_', ' ');

/// The Models & ML destination: each model arm as an engine (a dial for first-token p99 on a
/// 0–5 s scale, pistons for the requests running and waiting, a pulse per completion while it
/// serves); the Dagster pipeline as a river from the springs through bronze, the ingest lock,
/// silver, the GPU lock and gold to the sealers and what they publish; today's runs as drops on
/// the day, sized by how long they ran, failures in the error role.
class ModelsLive extends StatelessWidget {
  const ModelsLive({super.key, required this.supportingWidth});
  final double supportingWidth;

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final bool table = state.showAs == ShowAs.list;
    final MlWorkspace? ml = EstateData.ml;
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
                    '${EstateData.models.length} model arm${EstateData.models.length == 1 ? '' : 's'}${ml == null ? '' : ' · ${ml.runs.length} recent runs'}',
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.archivo(fontSize: 16, fontWeight: FontWeight.w600, color: LivePalette.ink),
                  ),
                ),
                if (ml?.uiUrl != null)
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(foregroundColor: LivePalette.ink, side: const BorderSide(color: LivePalette.outline), minimumSize: const Size(0, 36)),
                    onPressed: () => state.openUrl(ml!.uiUrl, what: 'Dagster'),
                    icon: const Icon(Icons.open_in_new, size: 16),
                    label: const Text('Open Dagster'),
                  ),
                const Spacer(),
                SegmentedButton<ShowAs>(
                  segments: const [ButtonSegment(value: ShowAs.map, label: Text('Engines')), ButtonSegment(value: ShowAs.list, label: Text('Table'))],
                  selected: {state.showAs},
                  onSelectionChanged: (s) => state.setShowAs(s.first),
                ),
                if (!state.paneOpen)
                  const PaneButton(),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(child: table ? const TableView() : const _Works()),
          ],
        ),
      ),
      supporting: const _ModelsPane(),
      supportingWidth: supportingWidth,
      open: state.paneOpen,
    );
  }
}

/// The board's layout: the engines on top, the river, the day's runs at the foot.
class _Plant {
  _Plant(this.height, this.now) {
    final double ty = height - 84;
    timelineY = ty;
    riverY = math.min(440, (296 + ty - 80) / 2 + 6);
    final List<ModelDeployment> arms = EstateData.models;
    for (final (i, m) in arms.take(3).indexed) {
      engines.add((m, Rect.fromLTWH(24 + i * 324.0, 20, 300, 252)));
    }
    final DateTime day = DateTime.fromMillisecondsSinceEpoch((now * 1000).round(), isUtc: true);
    dayStart = DateTime.utc(day.year, day.month, day.day).millisecondsSinceEpoch / 1000;
    final List<MlRun> runs = EstateData.ml?.runs ?? const [];
    for (final (i, r) in runs.indexed) {
      final num? at = r.startedAt;
      if (at == null || at < dayStart) continue;
      final double x = xAt((at - dayStart) / 3600);
      final double size = 3 + math.log(1 + (r.durationS ?? 0)) * 1.3;
      drops.add((r, Offset(x, ty - 14 - (i % 3) * 14.0), size));
    }
  }

  final double height;
  final double now;
  late final double timelineY, riverY;
  late final double dayStart;
  final List<(ModelDeployment, Rect)> engines = [];
  final List<(MlRun, Offset, double)> drops = [];

  static const double x0 = 60, x1 = 940;
  double xAt(num hour) => x0 + (x1 - x0) * hour / 24;

  (String, String)? hit(Offset b) {
    for (final (r, at, size) in drops) {
      if ((b - at).distance < size + 6) return ('run', r.id);
    }
    for (final (m, rect) in engines) {
      if (rect.contains(b)) return ('arm', m.id);
    }
    return null;
  }
}

class _Works extends StatefulWidget {
  const _Works();

  @override
  State<_Works> createState() => _WorksState();
}

class _WorksState extends State<_Works> with SingleTickerProviderStateMixin {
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

  double get _now => (EstateData.ml?.readAt ?? DateTime.now().millisecondsSinceEpoch / 1000).toDouble();

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    return LayoutBuilder(builder: (context, c) {
      // the works are a board in the Estate map's viewport: pointers arrive in board units
      final double h = BoardFit.heightFor(ZoomableBoard.room(context, c), min: 640, max: 820);
      final Size board = Size(1000, h);
      final _Plant plant = _Plant(h, _now);
      final BoardFit fit = BoardFit(board, h);
      return ZoomableBoard(
        board: board,
        child: MouseRegion(
          cursor: _hover == null ? MouseCursor.defer : SystemMouseCursors.click,
          onHover: (e) {
            final String? id = plant.hit(fit.toBoard(e.localPosition))?.$2;
            if (id != _hover) setState(() => _hover = id);
          },
          onExit: (_) => setState(() => _hover = null),
          child: GestureDetector(
            onTapUp: (e) {
              final (String, String)? hit = plant.hit(fit.toBoard(e.localPosition));
              if (hit == null) return;
              if (hit.$1 == 'run') {
                state.openMlRun(hit.$2);
              } else {
                state.selectModel(hit.$2);
                if (!state.paneOpen) state.togglePane();
              }
            },
            child: ValueListenableBuilder<double>(
              valueListenable: _t,
              builder: (context, t, _) => CustomPaint(size: board, painter: _WorksPainter(plant: plant, fit: fit, t: _reduce ? 3.2 : t, still: _reduce, selected: state.msel, hover: _hover, labels: _labels)),
            ),
          ),
        ),
      );
    });
  }
}

class _WorksPainter extends CustomPainter {
  _WorksPainter({required this.plant, required this.fit, required this.t, required this.still, required this.selected, required this.hover, required this.labels});
  final _Plant plant;
  final BoardFit fit;
  final double t;
  final bool still;
  final String selected;
  final String? hover;
  final BoardLabels labels;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    fit.apply(canvas);
    _engines(canvas);
    _river(canvas);
    _runs(canvas);
    canvas.restore();
  }

  /// Who calls an arm: the estate's lines into its workload.
  static List<String> callersOf(String arm) {
    final Set<String> out = {};
    bool isArm(String id) => id.endsWith('vllm-$arm') || id.endsWith('/$arm');
    for (final e in EstateData.edges) {
      if (isArm(e.to)) out.add(EstateData.nodeOrNull(e.from)?.name ?? e.from.split('/').last);
    }
    for (final k in ClusterScene.knownFlows) {
      if (isArm(k.$2)) out.add(EstateData.nodeOrNull(k.$1)?.name ?? k.$1.split('/').last);
    }
    return out.toList()..sort();
  }

  void _engines(Canvas canvas) {
    for (final (i, (m, box)) in plant.engines.indexed) {
      final bool on = m.id == selected || m.id == hover;
      canvas.drawRRect(RRect.fromRectAndRadius(box, const Radius.circular(EstateShape.card)), Paint()..color = LivePalette.low);
      canvas.drawRRect(RRect.fromRectAndRadius(box, const Radius.circular(EstateShape.card)), boardStroke(on ? LivePalette.ink : LivePalette.hair, on ? 2 : 1));
      final List<String> rt = m.rt.split(' · ');
      final String node = rt.last;
      labels.draw(canvas, box.topLeft + const Offset(20, 24), '${m.id.toUpperCase()} · ${rt.first} · $node', size: 10, spacing: 1.1, weight: FontWeight.w500);
      labels.draw(canvas, box.topLeft + const Offset(20, 40), m.ver.replaceFirst('http://', ''), size: 9.5, color: LivePalette.muted);
      final Offset c = box.topLeft + const Offset(92, 124);
      const double r = 58;
      // the dial: first-token p99 on a 0–5 s scale
      final Rect dial = Rect.fromCircle(center: c, radius: r + 12);
      canvas.drawArc(dial, 140 * math.pi / 180, 260 * math.pi / 180, false, boardStroke(LivePalette.hair, 6));
      canvas.drawArc(dial, 140 * math.pi / 180, 260 * math.pi / 180 * math.min(1, m.ttft / 5000), false, boardStroke(m.statusAccent ? LivePalette.ember : LivePalette.ink, 6));
      labels.draw(canvas, c + const Offset(0, r + 30), m.ttft >= 1000 ? '${(m.ttft / 1000).toStringAsFixed(1)} s' : '${m.ttft} ms', size: 13, weight: FontWeight.w500, align: TextAlign.center);
      labels.draw(canvas, c + const Offset(0, r + 44), 'first token, p99', size: 9.5, color: LivePalette.muted, align: TextAlign.center);
      // a pulse per completion while it serves
      if (m.rps > 0 && !still) {
        final double ph = fract(t * math.min(3, m.rps.toDouble()));
        if (ph < 0.35) canvas.drawCircle(c, 44 + ph * 80, boardStroke(LivePalette.ink.withValues(alpha: 0.4 * (1 - ph / 0.35)), 2));
      }
      // the block with its fins, the pistons inside for the requests running and waiting
      final RRect block = RRect.fromRectAndRadius(Rect.fromCenter(center: c, width: 80, height: 80), const Radius.circular(EstateShape.card));
      canvas.drawRRect(block, Paint()..color = LivePalette.white);
      canvas.drawRRect(block, boardStroke(LivePalette.ink, 2));
      for (int k = 0; k < 3; k++) {
        final double o = -24.0 + k * 24;
        for (final (a, b) in [
          (Offset(c.dx + o, c.dy - 40), Offset(c.dx + o, c.dy - 52)),
          (Offset(c.dx + o, c.dy + 40), Offset(c.dx + o, c.dy + 52)),
          (Offset(c.dx - 40, c.dy + o), Offset(c.dx - 52, c.dy + o)),
          (Offset(c.dx + 40, c.dy + o), Offset(c.dx + 52, c.dy + o)),
        ]) {
          canvas.drawLine(a, b, boardStroke(LivePalette.ink, 1.6));
        }
      }
      final double running = m.running ?? 0, waiting = m.waiting ?? 0;
      for (int b = 0; b < 4; b++) {
        final bool busy = b < running.round().clamp(0, 4);
        final double hh = busy ? 12 + 10 * (0.5 + 0.5 * math.sin(t * 9 + b * 1.3)) : 6 + 3 * (0.5 + 0.5 * math.sin(t * 1.2 + b + i));
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(c.dx - 26 + b * 14, c.dy + 24 - hh, 8, hh), const Radius.circular(EstateShape.bar)), Paint()..color = LivePalette.ink.withValues(alpha: busy ? 0.85 : 0.35));
      }
      final int ni = EstateData.k8sNode(node)?.color ?? i;
      canvas.drawCircle(c + const Offset(50, -50), 5, Paint()..color = LivePalette.node(ni));
      canvas.drawCircle(c + const Offset(50, -50), 5, boardStroke(LivePalette.white, 1.5));
      // the readings beside it
      final double rx = box.left + 190;
      labels.draw(canvas, Offset(rx, box.top + 84), m.rps.toString(), size: 28, weight: FontWeight.w600, mono: false);
      labels.draw(canvas, Offset(rx, box.top + 104), 'requests / s', size: 9.5, color: LivePalette.muted);
      labels.draw(canvas, Offset(rx, box.top + 134), '${running.round()} running', size: 11);
      labels.draw(canvas, Offset(rx, box.top + 150), '${waiting.round()} waiting', size: 11, color: waiting > 0 ? LivePalette.brassDeep : LivePalette.ink);
      labels.draw(canvas, Offset(rx, box.top + 166), '${m.err.toStringAsFixed(1)} % errors', size: 11, color: m.err > 0 ? LivePalette.emberDeep : LivePalette.muted);
      final List<String> callers = callersOf(m.id);
      if (callers.isNotEmpty) labels.draw(canvas, Offset(rx, box.top + 196), 'called by ${callers.take(2).join(', ')}', size: 9.5, color: LivePalette.sea);
    }
    if (plant.engines.length < 3) {
      final double x = 24 + plant.engines.length * 324.0 + 8;
      labels.draw(canvas, Offset(x, 48), 'THE ARMS', size: 10, spacing: 1.1, color: LivePalette.muted);
      labels.draw(canvas, Offset(x, 70), 'vLLM in namespace llm, one per GPU node.', size: 12, mono: false, color: LivePalette.inkSoft);
      labels.draw(canvas, Offset(x, 88), 'The dial is first-token p99 on 0–5 s.', size: 12, mono: false, color: LivePalette.inkSoft);
      labels.draw(canvas, Offset(x, 106), 'Pistons pump for requests running.', size: 12, mono: false, color: LivePalette.inkSoft);
    }
  }

  void _station(Canvas canvas, double x, String label, String sub, String kind, {Color tone = const Color(0xFFF3EAD6), String? hint}) {
    final double y = plant.riverY;
    switch (kind) {
      case 'lock':
        final RRect lock = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(x, y), width: 14, height: 60), const Radius.circular(EstateShape.tag));
        canvas.drawRRect(lock, Paint()..color = LivePalette.white);
        canvas.drawRRect(lock, boardStroke(LivePalette.ink, 1.6));
        canvas.drawLine(Offset(x - 7, y), Offset(x + 7, y), boardStroke(LivePalette.ink, 1.2));
      case 'pool':
        final RRect pool = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(x, y), width: 92, height: 52), const Radius.circular(EstateShape.card));
        canvas.drawRRect(pool, Paint()..color = tone);
        canvas.drawRRect(pool, boardStroke(LivePalette.ink, 1.4));
      case 'empty':
        final RRect pool = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(x, y), width: 80, height: 44), const Radius.circular(EstateShape.card));
        canvas.drawRRect(pool, Paint()..color = LivePalette.white);
        canvas.save();
        canvas.clipRRect(pool);
        for (double s = x - 80; s < x + 80; s += 6) {
          canvas.drawLine(Offset(s, y + 22), Offset(s + 44, y - 22), boardStroke(LivePalette.ink.withValues(alpha: 0.25), 1));
        }
        canvas.restore();
        canvas.drawPath(dashPath(Path()..addRRect(pool), 3, 3), boardStroke(LivePalette.muted, 1.2));
      default:
        canvas.drawCircle(Offset(x, y), 20, Paint()..color = LivePalette.white);
        canvas.drawCircle(Offset(x, y), 20, boardStroke(LivePalette.ink, 1.6));
        canvas.drawLine(Offset(x - 26, y), Offset(x + 26, y), boardStroke(LivePalette.ink, 1.6));
    }
    if (hint != null) labels.draw(canvas, Offset(x, y), hint, size: 10, weight: FontWeight.w500, align: TextAlign.center);
    labels.draw(canvas, Offset(x, y + 48), label, size: 12.5, weight: FontWeight.w600, mono: false, align: TextAlign.center, halo: LivePalette.white);
    if (sub.isNotEmpty) labels.draw(canvas, Offset(x, y + 62), sub, size: 9.5, color: LivePalette.muted, align: TextAlign.center, halo: LivePalette.white);
  }

  void _river(Canvas canvas) {
    final double ry = plant.riverY;
    final List<Offset> river = [Offset(40, ry), Offset(220, ry), Offset(360, ry + 6), Offset(520, ry - 4), Offset(680, ry + 4), Offset(820, ry), Offset(960, ry)];
    canvas.drawPath(polylinePath(river), boardStroke(const Color(0xFFDFE7EE), 44));
    canvas.drawPath(polylinePath(river), boardStroke(const Color(0xFFCFDBE6), 2));
    // the river runs while a run is in flight or queued, or for two minutes after one ends;
    // otherwise it lies still
    final MlWorkspace? workspace = EstateData.ml;
    final num now = workspace?.readAt ?? plant.now;
    bool recent(num? at) => at != null && now - at < 120;
    final bool flowing = workspace != null && ((workspace.running ?? 0) > 0 || (workspace.queued ?? 0) > 0 || workspace.runs.any((r) => r.statusKind == 'running' || recent(r.endedAt)));
    if (!still && flowing) {
      for (int i = 0; i < 30; i++) {
        final Offset q = pointAlong(river, fract(i / 30 + t * 0.025));
        canvas.drawCircle(q + Offset(0, math.sin(t * 2 + i) * 9), 1.6, Paint()..color = const Color(0xFF7F9AB3).withValues(alpha: 0.8));
      }
    }
    labels.draw(canvas, Offset(24, ry - 120), 'THE PIPELINE AS A RIVER · LOCKS HOLD ONE RUN AT A TIME', size: 9.5, spacing: 1, color: LivePalette.muted);

    // the springs: the pollers and the ingest schedules well up into it
    final LakeWorkspace? lake = EstateData.lake;
    final MlWorkspace? ml = EstateData.ml;
    // each wells up only while its run is going or for two minutes after it last wrote
    final List<(String, String, bool)> springs = [
      for (final s in ml?.schedules ?? const <MlSchedule>[])
        if (s.name.contains('ingest') && (s.location ?? '').contains('lab'))
          (
            _pretty(s.name),
            s.running ? 'next ${utcClock(s.nextTickAt)}' : 'paused',
            ml!.runs.any((r) => r.job.contains('ingest') && r.location == s.location && (r.statusKind == 'running' || recent(r.endedAt))),
          ),
      for (final p in lake?.pollers ?? const <LakePoller>[]) (p.name, p.scheduleWords, p.active > 0 || (lake!.now - (p.lastSuccessAt ?? 0)) < 120),
    ].take(2).toList();
    for (final (i, (name, sub, welling)) in springs.indexed) {
      final double x = 70.0 + i * 100;
      final double ph = fract(t / 2.4 + i * 0.5);
      if (!still && welling) canvas.drawCircle(Offset(x, ry - 70), 6 + ph * 18, boardStroke(LivePalette.ink.withValues(alpha: 0.6 * (1 - ph)), 1.4));
      canvas.drawCircle(Offset(x, ry - 70), 6, Paint()..color = LivePalette.white);
      canvas.drawCircle(Offset(x, ry - 70), 6, boardStroke(LivePalette.ink, 1.6));
      canvas.drawLine(Offset(x, ry - 62), Offset(x + 20, ry - 22), boardStroke(LivePalette.ink.withValues(alpha: 0.5), 1.2));
      labels.draw(canvas, Offset(x, ry - 96), name, size: 12, weight: FontWeight.w600, mono: false, align: TextAlign.center, halo: LivePalette.white);
      labels.draw(canvas, Offset(x, ry - 84), sub, size: 9, color: LivePalette.muted, align: TextAlign.center, halo: LivePalette.white);
    }

    LakeBucket? bucket(String name) => lake?.buckets.where((b) => b.name == name).firstOrNull;
    MlPool? pool(String name) => ml?.pools.where((p) => p.pool == name).firstOrNull;
    String held(MlPool? p) => p == null ? 'not read' : '${p.running} of ${p.limit ?? '—'}${p.queued > 0 ? ' · ${p.queued} queued' : ''}';
    final LakeBucket? bronze = bucket('bronze');
    final List<LakeBucket> silver = [for (final b in lake?.buckets ?? const <LakeBucket>[]) if (b.name.startsWith('silver')) b];
    final LakeBucket? goldLab = bucket('gold-lab'), goldProd = bucket('gold-prod');
    final MlPool? ingest = pool('ingest'), gpu = pool('gpu');
    final bool sealers = EstateData.nodes.any((n) => n.name.contains('sealer'));
    // the stations down the river, evenly spaced; silver joins once it holds something
    final List<(String, String, String, Color, MlPool?)> stations = [
      ('bronze', bronze == null ? '' : bronze.sizeWords, 'pool', const Color(0xFFE9DDCB), null),
      ('ingest', 'lock · ${held(ingest)}', 'lock', LivePalette.white, ingest),
      if (silver.any((b) => !b.empty)) ('silver', bytesWords(silver.fold<num>(0, (n, b) => n + (b.bytes ?? 0))), 'pool', const Color(0xFFF6F5F1), null),
      ('gpu', 'lock · ${held(gpu)}', 'lock', LivePalette.white, gpu),
      ('gold', [if (goldLab != null) 'lab ${bytesWords(goldLab.bytes)}', if (goldProd != null) 'prod ${bytesWords(goldProd.bytes)}'].join(' · '), 'pool', const Color(0xFFF1E4C4), null),
      ('sealers', sealers ? 'lab · prod' : 'not read', 'out', LivePalette.white, null),
      ('published', 'NATS KV', 'out', LivePalette.white, null),
    ];
    for (final (i, (label, sub, kind, tone, p)) in stations.indexed) {
      final double x = 270 + i * (900 - 270) / (stations.length - 1);
      _station(canvas, x, label, sub, kind, tone: tone);
      // a lock with a run in it glows
      if (p != null && p.running > 0) canvas.drawCircle(Offset(x, ry), 24 + 4 * math.sin(t * 3), boardStroke(LivePalette.sea.withValues(alpha: 0.6), 2));
    }
  }

  void _runs(Canvas canvas) {
    final double ty = plant.timelineY;
    labels.draw(canvas, Offset(_Plant.x0, ty - 92), 'TODAY’S RUNS · UTC · DROP SIZE = DURATION · RED = FAILED · TAP ONE TO OPEN IT IN DAGSTER', size: 9.5, spacing: 0.9, color: LivePalette.muted);
    canvas.drawLine(Offset(_Plant.x0, ty), Offset(_Plant.x1, ty), boardStroke(LivePalette.ink.withValues(alpha: 0.5), 1.2));
    for (int h = 0; h <= 24; h += 3) {
      final double x = plant.xAt(h);
      canvas.drawLine(Offset(x, ty - 4), Offset(x, ty + 4), boardStroke(LivePalette.ink.withValues(alpha: 0.5), 1));
      labels.draw(canvas, Offset(x, ty + 18), '${h.toString().padLeft(2, '0')}:00', size: 9.5, color: LivePalette.muted, align: TextAlign.center);
    }
    final double nowH = (plant.now - plant.dayStart) / 3600;
    final double nowX = plant.xAt(nowH);
    canvas.drawPath(dashPath(polylinePath([Offset(nowX, ty - 70), Offset(nowX, ty + 8)]), 2, 3), boardStroke(LivePalette.ink.withValues(alpha: 0.6), 1));
    labels.draw(canvas, Offset(nowX + 4, ty - 62), 'now ${utcClock(plant.now)}', size: 9.5);
    // the playhead sweeps the day so far; a drop lands as it passes
    final double play = still ? nowH : fract(t / 16) * nowH;
    canvas.drawLine(Offset(plant.xAt(play), ty - 76), Offset(plant.xAt(play), ty), boardStroke(LivePalette.sea.withValues(alpha: 0.8), 1.6));
    for (final (r, at, size) in plant.drops) {
      final double startH = ((r.startedAt ?? 0) - plant.dayStart) / 3600;
      final double since = play - startH;
      final bool landed = since >= 0;
      double y = at.dy;
      if (landed && since < 0.6 && !still) {
        final double u = since / 0.6;
        y = ty - 70 + (at.dy - (ty - 70)) * (1 - math.pow(1 - u, 2));
      }
      final bool failed = r.statusKind == 'failed', running = r.statusKind == 'running', gpu = r.pool == 'gpu';
      final Path drop = Path()
        ..moveTo(at.dx, y - size * 1.7)
        ..cubicTo(at.dx + size, y - size * 0.6, at.dx + size, y + size, at.dx, y + size)
        ..cubicTo(at.dx - size, y + size, at.dx - size, y - size * 0.6, at.dx, y - size * 1.7)
        ..close();
      final double op = landed ? 1 : 0.25;
      canvas.drawPath(drop, Paint()..color = (failed ? LivePalette.ember : gpu ? LivePalette.ink : LivePalette.white).withValues(alpha: op));
      canvas.drawPath(drop, boardStroke((failed ? LivePalette.ember : running ? LivePalette.sea : LivePalette.ink).withValues(alpha: op), r.id == hover ? 2.4 : 1.3));
    }
    // the key
    canvas.drawCircle(Offset(plant.xAt(0.4), ty + 40), 5, Paint()..color = LivePalette.ink);
    labels.draw(canvas, Offset(plant.xAt(0.4) + 10, ty + 40), 'on the gpu pool', size: 9.5);
    canvas.drawCircle(Offset(plant.xAt(4.6), ty + 40), 5, Paint()..color = LivePalette.white);
    canvas.drawCircle(Offset(plant.xAt(4.6), ty + 40), 5, boardStroke(LivePalette.ink, 1.3));
    labels.draw(canvas, Offset(plant.xAt(4.6) + 10, ty + 40), 'ingest and the rest', size: 9.5);
    canvas.drawCircle(Offset(plant.xAt(9.6), ty + 40), 5, Paint()..color = LivePalette.ember);
    labels.draw(canvas, Offset(plant.xAt(9.6) + 10, ty + 40), 'failed', size: 9.5);
  }

  @override
  bool shouldRepaint(_WorksPainter old) => true;
}

/// Beside the works: the day in sentences, the pools, the clock, the sensors; or one arm.
class _ModelsPane extends StatelessWidget {
  const _ModelsPane();

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final ModelDeployment? m = EstateData.models.where((x) => x.id == state.msel).firstOrNull;
    return Material(type: MaterialType.transparency, child: m == null ? const _Day() : _Arm(m: m));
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

class _Day extends StatelessWidget {
  const _Day();

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final List<ModelDeployment> arms = EstateData.models;
    final MlWorkspace? ml = EstateData.ml;
    final List<ModelDeployment> busy = [for (final a in arms) if (a.rps > 0 || (a.running ?? 0) > 0 || (a.waiting ?? 0) > 0) a];
    final String armsWords = arms.isEmpty ? 'No arms read.' : busy.isEmpty ? (arms.length == 2 ? 'Both arms idle.' : arms.length == 1 ? 'The arm is idle.' : 'Every arm idle.') : '${busy.map((a) => a.id).join(' and ')} serving.';
    final int ok = ml?.succeeded24h ?? 0, bad = ml?.failed24h ?? 0;
    final List<MlRun> failed = [for (final r in ml?.runs ?? const <MlRun>[]) if (r.statusKind == 'failed') r];
    final List<MlSchedule> clock = [...ml?.schedules ?? const <MlSchedule>[]]..sort((a, b) => (a.nextTickAt ?? double.infinity).compareTo(b.nextTickAt ?? double.infinity));
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
      children: [
        Row(
          children: [
            Expanded(child: _overline('${arms.length} ARMS${ml == null ? '' : ' · DAGSTER · ${ml.locations.length} CODE LOCATIONS'}')),
            IconButton(tooltip: 'Close the pane', visualDensity: VisualDensity.compact, onPressed: state.togglePane, icon: const Icon(Icons.keyboard_double_arrow_right, size: 20)),
          ],
        ),
        _headline('$armsWords${ml == null ? '' : ' $ok of ${ok + bad} runs succeeded in 24 h.'}'),
        const SizedBox(height: 10),
        _body(failed.isEmpty
            ? 'No run failed in the runs read.'
            : 'Failed: ${failed.take(4).map((r) => '${_pretty(r.job)} at ${utcClock(r.startedAt)}').join(', ')}${failed.length > 4 ? ' and ${failed.length - 4} more' : ''}.'),
        if (ml != null && ml.pools.isNotEmpty) ...[
          _caption('POOLS · EACH LOCK HOLDS ITS LIMIT'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final p in ml.pools)
                Container(
                  width: 104,
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  decoration: BoxDecoration(color: LivePalette.white, borderRadius: BorderRadius.circular(EstateShape.card)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Text(p.pool, style: GoogleFonts.archivo(fontSize: 13.5, fontWeight: FontWeight.w600, color: LivePalette.ink)),
                      Text('${p.running} / ${p.limit ?? '—'} · ${p.queued} queued', style: GoogleFonts.ibmPlexMono(fontSize: 11.5, color: p.queued > 0 ? LivePalette.brassDeep : LivePalette.inkSoft)),
                    ],
                  ),
                ),
            ],
          ),
        ],
        if (clock.isNotEmpty) ...[
          _caption('NEXT ON THE CLOCK · UTC'),
          for (final s in clock)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: Icon(s.running ? Icons.schedule : Icons.pause_circle_outline, color: LivePalette.ink),
              title: Text('${_pretty(s.name)}${s.location == null ? '' : ' · ${s.location!.split('-').last}'}', style: GoogleFonts.archivo(fontSize: 14, fontWeight: FontWeight.w600, color: LivePalette.ink)),
              subtitle: Text(s.running ? '${scheduleWords(s)} · UTC' : 'paused', maxLines: 1, overflow: TextOverflow.ellipsis, style: GoogleFonts.archivo(fontSize: 12, color: LivePalette.muted)),
              trailing: Text(s.running ? utcClock(s.nextTickAt) : '—', style: GoogleFonts.ibmPlexMono(fontSize: 12, color: LivePalette.ink)),
            ),
        ],
        if (ml != null && ml.sensors.isNotEmpty) ...[
          _caption('SENSORS'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final s in ml.sensors)
                Container(
                  height: 28,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(color: s.running ? LivePalette.white : LivePalette.quiet, borderRadius: BorderRadius.circular(EstateShape.control), border: Border.all(color: LivePalette.outline)),
                  child: Center(widthFactor: 1, child: Text('${_pretty(s.name)} · ${s.location?.split('-').last ?? ''} · ${s.running ? 'on' : 'off'}', style: GoogleFonts.archivo(fontSize: 12, color: s.running ? LivePalette.ink : LivePalette.muted))),
                ),
            ],
          ),
        ],
        if (arms.isNotEmpty) ...[
          _caption('THE ARMS'),
          for (final a in arms)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(a.id, style: GoogleFonts.archivo(fontSize: 14, fontWeight: FontWeight.w600, color: LivePalette.ink)),
              subtitle: Text('${a.rt} · first token ${a.ttft} ms', style: GoogleFonts.archivo(fontSize: 12, color: LivePalette.muted)),
              trailing: Text(a.status, style: GoogleFonts.ibmPlexMono(fontSize: 11.5, color: a.statusAccent ? LivePalette.emberDeep : LivePalette.ink)),
              onTap: () => state.selectModel(a.id),
            ),
        ],
      ],
    );
  }
}

class _Arm extends StatelessWidget {
  const _Arm({required this.m});
  final ModelDeployment m;

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final List<String> callers = _WorksPainter.callersOf(m.id);
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 24, 20),
      children: [
        Row(
          children: [
            IconButton(tooltip: 'Back to the day', visualDensity: VisualDensity.compact, onPressed: () => state.selectModel(''), icon: const Icon(Icons.arrow_back, size: 20)),
            Expanded(child: _overline('MODEL · ${m.kind}')),
            IconButton(tooltip: 'Close the pane', visualDensity: VisualDensity.compact, onPressed: state.togglePane, icon: const Icon(Icons.keyboard_double_arrow_right, size: 20)),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(left: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _headline(m.id),
              const SizedBox(height: 4),
              _body('${m.rt} · ${m.ver}'),
              const SizedBox(height: 14),
              Row(
                children: [
                  _stat('REQ / S', '${m.rps}'),
                  _stat('TTFT P99', m.ttft >= 1000 ? '${(m.ttft / 1000).toStringAsFixed(1)} s' : '${m.ttft} ms'),
                  _stat('ERRORS', '${m.err.toStringAsFixed(1)} %', warn: m.err > 0),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  _stat('RUNNING', '${(m.running ?? 0).round()}'),
                  _stat('WAITING', '${(m.waiting ?? 0).round()}', warn: (m.waiting ?? 0) > 0),
                  _stat('STATUS', m.status, warn: m.statusAccent),
                ],
              ),
              _caption('CALLED BY'),
              _body(callers.isEmpty ? 'No caller drawn on the estate.' : callers.join(', ')),
              _caption('MEASURED'),
              _body('Requests, time to first token, failures and the queue come from the arm’s /metrics. Changes to the arms arrive as pull requests.'),
            ],
          ),
        ),
      ],
    );
  }
}
