import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/estate_theme.dart';
import '../console_state.dart';
import '../model/estate_data.dart';

/// "Since you left": open on load, over the whole body row. Five numbered
/// sections, the night timeline, the handoff. Every line opens the thing it
/// names.
class Briefing extends StatelessWidget {
  const Briefing({super.key});

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final EstateColors colors = context.estate;
    final TextTheme text = Theme.of(context).textTheme;
    final Color ember = EstateTokens.accents['ember']!;
    final bool live = EstateData.isLive;
    // Live: the service's rows (pending asks, PRs awaiting review, Kustomizations not ready);
    // every row's `go` opens the thing it names (agents:watcher, tray, estate:<id>).
    final List<BriefRow> needs = state.needsRows;
    // a visitor reads it in the third person: what the estate has been doing, not what waits on its owner
    final bool visitor = state.visitor;
    return Semantics(
      label: visitor ? 'Lately on the estate' : 'Since you left',
      container: true,
      child: Material(
        // the redesign's surface: paper, extra-large corners, a level-3 shadow instead of a frame
        color: const Color(0xFFFBFAF7),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(EstateShape.pane)),
        elevation: 3,
        shadowColor: Colors.black26,
        surfaceTintColor: Colors.transparent,
        child: LayoutBuilder(builder: (context, box) {
          final bool narrow = box.maxWidth < 900;
          final Widget left = _Column(children: [
            _Section(
              title: visitor ? '1 · NEEDS ATTENTION' : '1 · NEEDS YOU NOW',
              color: ember,
              underline: true,
              rows: needs,
              empty: visitor ? 'Nothing needs attention.' : live ? 'Nothing needs you. No ask waits, no pull request awaits review, Flux is ready.' : 'Nothing needs you. Go get coffee.',
              state: state,
            ),
            _Section(title: visitor ? '2 · LATELY' : '2 · WHAT HAPPENED OVERNIGHT', rows: collapseRows(EstateData.overnight), empty: live ? 'No warnings lately.' : null, state: state),
            if (!live)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Semantics(
                  label: 'The night from 18:00 to 08:00 with incidents and changes marked',
                  image: true,
                  child: SizedBox(height: 62, width: 560, child: CustomPaint(painter: _NightPainter(ink: scheme.onSurface, accent: scheme.primary, muted: colors.mutedInk))),
                ),
              ),
            _Section(title: '5 · COMING TODAY', rows: EstateData.comingToday, empty: live ? 'Nothing scheduled.' : null, state: state),
          ]);
          final Widget right = _Column(children: [
            // Live, the audit's last rows join the rollouts (the service merges them).
            _Section(title: '3 · WHAT CHANGED · BY WHO', rows: EstateData.changedByWho, empty: live ? 'Nothing changed: no rollout, no action, no pull request.' : null, state: state),
            // the owner's notes to themself (yesterday's comparison, the handoff) are not a visitor's
            if (!visitor || EstateData.different.isNotEmpty)
              _Section(title: '4 · DIFFERENT FROM YESTERDAY', rows: EstateData.different, empty: live ? 'Yesterday arrives with the store’s history.' : null, state: state),
            if (!visitor)
            Container(
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              decoration: BoxDecoration(color: const Color(0xFFF3F0EA), borderRadius: BorderRadius.circular(EstateShape.card)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  Text(EstateData.handoffCaption, style: text.labelSmall),
                  Text(EstateData.handoffText, style: GoogleFonts.newsreader(fontSize: 15, height: 1.45, color: scheme.onSurface)),
                ],
              ),
            ),
          ]);
          final Widget open = FilledButton(onPressed: () => state.go(null), style: FilledButton.styleFrom(backgroundColor: scheme.onSurface, foregroundColor: scheme.surface, minimumSize: const Size(0, 40)), child: Text(visitor ? 'Open the map' : 'Got it · open the console'));
          return Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(visitor ? 'LATELY ON THE ESTATE' : live ? 'SINCE YOU LEFT' : 'SINCE YOU LEFT · YESTERDAY 18:02 → TODAY 08:05', style: text.labelSmall!.copyWith(color: scheme.primary)),
              const SizedBox(height: 6),
              if (narrow) ...[
                Text(state.briefHeadline, style: GoogleFonts.newsreader(fontSize: 27, height: 1.2, fontWeight: FontWeight.w400, color: scheme.onSurface)),
                const SizedBox(height: 10),
                Align(alignment: Alignment.centerLeft, child: open),
              ] else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(child: Text(state.briefHeadline, style: GoogleFonts.newsreader(fontSize: 27, height: 1.2, fontWeight: FontWeight.w400, color: scheme.onSurface))),
                    const SizedBox(width: 16),
                    // The replay is the board's night; nothing records the live one yet.
                    if (!live) ...[
                      OutlinedButton(onPressed: state.replayNight, style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)), child: const Text('▶ Replay the night')),
                      const SizedBox(width: 8),
                    ],
                    open,
                  ],
                ),
              const SizedBox(height: 12),
              Expanded(
                // narrow, the sections stack in one column; wide, two
                child: narrow
                    ? ListView(children: [left, right])
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: SingleChildScrollView(child: left)),
                          const SizedBox(width: 24),
                          Expanded(child: SingleChildScrollView(child: right)),
                        ],
                      ),
              ),
              if (!live) ...[
                const SizedBox(height: 8),
                Text('EVERY LINE OPENS THE THING IT NAMES · THIS NIGHT IS SIMULATED', style: text.labelSmall),
              ],
            ],
          ),
          );
        }),
      ),
    );
  }
}

/// One column of the brief's sections.
class _Column extends StatelessWidget {
  const _Column({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.rows, required this.state, this.color, this.underline = false, this.empty});
  final String title;
  final List<BriefRow> rows;
  final ConsoleState state;
  final Color? color;
  final bool underline;
  final String? empty;

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final EstateColors colors = context.estate;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.only(bottom: 4),
            decoration: underline ? BoxDecoration(border: Border(bottom: BorderSide(color: color!, width: 2))) : null,
            child: Text(title, style: text.labelSmall!.copyWith(color: color)),
          ),
          if (rows.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(empty ?? '', style: text.bodyMedium!.copyWith(color: colors.mutedInk))),
          for (final r in rows)
            InkWell(
              onTap: () => state.go(r.go),
              child: Container(
                constraints: const BoxConstraints(minHeight: 36),
                padding: const EdgeInsets.symmetric(vertical: 5),
                decoration: BoxDecoration(border: Border(bottom: BorderSide(color: colors.quiet))),
                child: Row(
                  children: [
                    if (r.who != null) SizedBox(width: 76, child: Text(r.who!, style: GoogleFonts.ibmPlexMono(fontSize: 9, fontWeight: FontWeight.w500, color: r.accentWho ? scheme.primary : colors.mutedInk))),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(r.title, style: TextStyle(fontSize: 13, color: r.accentTitle ? scheme.primary : scheme.onSurface)),
                          Text(r.sub, style: TextStyle(fontSize: 11, color: r.accentSub ? scheme.primary : colors.mutedInk)),
                        ],
                      ),
                    ),
                    const Text('→', style: TextStyle(color: Color(0xFFB9B5AD))),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 18:00 → 08:00: hour ticks, incident bars in the accent, change flags.
class _NightPainter extends CustomPainter {
  const _NightPainter({required this.ink, required this.accent, required this.muted});
  final Color ink;
  final Color accent;
  final Color muted;

  @override
  void paint(Canvas canvas, Size size) {
    const double w = 540, base = 44;
    double x(double hour) => (hour - 18) / 14 * w;
    final Paint tick = Paint()..color = const Color(0xFFB9B5AD)..strokeWidth = 1;
    canvas.drawLine(const Offset(0, base), const Offset(w, base), tick);
    for (int h = 18; h <= 32; h++) {
      canvas.drawLine(Offset(x(h.toDouble()), base), Offset(x(h.toDouble()), base + (h.isEven ? 6 : 3)), tick);
      if (h.isEven) {
        final String label = '${(h % 24).toString().padLeft(2, '0')}:00';
        final TextPainter tp = TextPainter(text: TextSpan(text: label, style: GoogleFonts.ibmPlexMono(fontSize: 7, color: muted)), textDirection: TextDirection.ltr)..layout();
        tp.paint(canvas, Offset(h == 18 ? 0 : h == 32 ? w - tp.width : x(h.toDouble()) - tp.width / 2, base + 8));
      }
    }
    void bar(double from, double to, double y, String label) {
      canvas.drawRect(Rect.fromLTWH(x(from), y, x(to) - x(from), 10), Paint()..color = accent);
      final TextPainter tp = TextPainter(text: TextSpan(text: label, style: GoogleFonts.ibmPlexMono(fontSize: 7, color: accent)), textDirection: TextDirection.ltr)..layout();
      tp.paint(canvas, Offset(x(to) + 4, y));
    }
    bar(26 + 10 / 60, 26 + 28 / 60, 8, 'api-svc 02:10–02:28');
    bar(26 + 31 / 60, 26 + 35 / 60, 20, 'sql-prod 02:31–02:35');
    void flag(double hour, Color c) {
      final double fx = x(hour).clamp(0, w);
      canvas.drawLine(Offset(fx, base), Offset(fx, base - 14), Paint()..color = c..strokeWidth = 1.2);
      canvas.drawPath(Path()..moveTo(fx, base - 14)..lineTo(fx + 8, base - 11)..lineTo(fx, base - 8)..close(), Paint()..color = c);
    }
    flag(17 + 40 / 60, ink);
    flag(21 + 5 / 60, ink);
    flag(25 + 58 / 60, ink);
    flag(27 + 12 / 60, accent);
    final TextPainter legend = TextPainter(text: TextSpan(text: '▮ INCIDENTS   ▸ CHANGES (RED = BY HAND)', style: GoogleFonts.ibmPlexMono(fontSize: 7, letterSpacing: 0.6, color: muted)), textDirection: TextDirection.ltr)..layout();
    legend.paint(canvas, const Offset(0, -2));
  }

  @override
  bool shouldRepaint(covariant _NightPainter old) => false;
}

/// The same event read again and again (a ReplicaSet failing to create each tick) is one row,
/// counted ("· ×10"), in the order it first came.
List<BriefRow> collapseRows(List<BriefRow> rows) {
  final Map<String, (BriefRow, int)> seen = {};
  for (final r in rows) {
    final String key = '${r.title}\u0000${r.sub.split(' · ').skip(1).join(' · ')}';
    final (BriefRow, int)? had = seen[key];
    seen[key] = had == null ? (r, 1) : (had.$1, had.$2 + 1);
  }
  return [
    for (final (r, n) in seen.values)
      n == 1 ? r : BriefRow(r.title, '${r.sub.replaceFirst(RegExp(r'\s*·\s*$'), '')} · ×$n', who: r.who, accentTitle: r.accentTitle, accentSub: r.accentSub, accentWho: r.accentWho, go: r.go),
  ];
}
