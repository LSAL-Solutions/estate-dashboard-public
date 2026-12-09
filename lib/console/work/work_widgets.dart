import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/estate_theme.dart';
import '../live/palette.dart';
import '../model/work.dart';
import 'work_palette.dart';

/// The small pieces every Work board shares: chips, badges, bars, dots and the ask's options.
///
/// The type comes from the bundled fonts only (assets/google_fonts): IBM Plex Mono 400 and 500,
/// Archivo 400–600, Newsreader 400 and 500. A heavier weight is drawn at the heaviest bundled one,
/// so nothing is ever fetched at run time (and no test waits on a font that never arrives).

TextStyle workMono(double size, {Color color = LivePalette.muted, FontWeight weight = FontWeight.w400, double spacing = 0}) =>
    GoogleFonts.ibmPlexMono(fontSize: size, color: color, fontWeight: weight.value > 500 ? FontWeight.w500 : weight, letterSpacing: spacing);

TextStyle workSans(double size, {Color color = LivePalette.ink, FontWeight weight = FontWeight.w400, double? height}) =>
    GoogleFonts.archivo(fontSize: size, color: color, fontWeight: weight.value > 600 ? FontWeight.w600 : weight, height: height);

TextStyle workSerif(double size, {double? height, Color color = LivePalette.ink}) =>
    GoogleFonts.newsreader(fontSize: size, height: height, fontWeight: FontWeight.w500, letterSpacing: -0.01 * size, color: color);

/// An overline: mono 11, spaced, muted, said in capitals.
class Overline extends StatelessWidget {
  const Overline(this.text, {super.key, this.color = LivePalette.muted});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Text(text.toUpperCase(), style: workMono(11, color: color, spacing: 0.9));
}

/// A filled round dot.
class Dot extends StatelessWidget {
  const Dot(this.color, {super.key, this.size = 8});
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(width: size, height: size, decoration: BoxDecoration(color: color, shape: BoxShape.circle));
}

/// The running dot: sea, with a ring that breathes out every 1.8 s; still when motion is off.
class PulseDot extends StatefulWidget {
  const PulseDot({super.key, this.size = 8, this.color = WorkPalette.runDot});
  final double size;
  final Color color;

  @override
  State<PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<PulseDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final double v = _c.value < 0.7 ? _c.value / 0.7 : 1;
          return Container(
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              color: widget.color,
              shape: BoxShape.circle,
              boxShadow: [if (_c.isAnimating) BoxShadow(color: widget.color.withValues(alpha: 0.45 * (1 - v)), spreadRadius: 6 * v)],
            ),
          );
        },
      );
}

/// FEAT, FIX, CHORE (outlined) or ALERT (filled).
class KindChip extends StatelessWidget {
  const KindChip(this.kind, {super.key});
  final WorkKind kind;

  @override
  Widget build(BuildContext context) {
    final (Color fg, Color? border, Color? fill) = switch (kind) {
      WorkKind.feat => (WorkPalette.runInk, const Color(0xFFB9CDE0), null),
      WorkKind.fix => (WorkPalette.askInk, const Color(0xFFE5B9AA), null),
      WorkKind.chore => (WorkPalette.soft, LivePalette.border, null),
      WorkKind.alert => (WorkPalette.askInk, null, WorkPalette.askSoft),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(EstateShape.tag), border: border == null ? null : Border.all(color: border)),
      child: Text(kind.label, style: workMono(10, color: fg, weight: FontWeight.w500, spacing: 0.8)),
    );
  }
}

/// P1 in brass; any other priority in sea.
class PriChip extends StatelessWidget {
  const PriChip(this.priority, {super.key});
  final int priority;

  @override
  Widget build(BuildContext context) {
    final bool p1 = priority <= 1;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(color: p1 ? WorkPalette.reviewSoft : WorkPalette.runSoft, borderRadius: BorderRadius.circular(EstateShape.tag)),
      child: Text('P$priority', style: workMono(10.5, color: p1 ? WorkPalette.reviewInk : WorkPalette.runInk)),
    );
  }
}

/// A rounded word on a tinted ground: the shape every Work state pill takes.
class StatePill extends StatelessWidget {
  const StatePill(this.text, {super.key, required this.fg, required this.bg, this.dot, this.pulse = false, this.height = 20, this.size = 10});
  final String text;
  final Color fg;
  final Color bg;
  final Color? dot;
  final bool pulse;
  final double height;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(height / 2)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 5,
          children: [
            if (dot != null) pulse ? PulseDot(size: 6, color: dot!) : Dot(dot!, size: 6),
            Text(text, style: workMono(size, color: fg, weight: FontWeight.w500, spacing: 0.6)),
          ],
        ),
      );
}

/// "RUNNING", with the breathing dot.
class RunningBadge extends StatelessWidget {
  const RunningBadge({super.key});

  @override
  Widget build(BuildContext context) => const StatePill('RUNNING', fg: WorkPalette.runInk, bg: WorkPalette.runSoft, dot: WorkPalette.runDot, pulse: true);
}

/// "ASKS YOU", in the waiting red.
class AsksBadge extends StatelessWidget {
  const AsksBadge({super.key, this.text = 'ASKS YOU'});
  final String text;

  @override
  Widget build(BuildContext context) => StatePill(text, fg: WorkPalette.askInk, bg: WorkPalette.askSoft);
}

/// A project's health, in a word.
class HealthChip extends StatelessWidget {
  const HealthChip(this.health, {super.key});
  final String health;

  @override
  Widget build(BuildContext context) {
    final (Color fg, Color bg) = WorkPalette.health(health);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(EstateShape.card)),
      child: Text(health.toUpperCase(), style: workMono(10.5, color: fg, spacing: 0.6)),
    );
  }
}

/// A check that passed: green outline, dot and name.
class CheckChip extends StatelessWidget {
  const CheckChip(this.name, {super.key});
  final String name;

  @override
  Widget build(BuildContext context) => Container(
        height: 20,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(border: Border.all(color: WorkPalette.passHair), borderRadius: BorderRadius.circular(EstateShape.tag)),
        child: Row(mainAxisSize: MainAxisSize.min, spacing: 4, children: [const Dot(WorkPalette.passDot, size: 6), Text(name, style: workMono(10.5, color: WorkPalette.passInk))]),
      );
}

/// Done, review, doing and todo as one bar; backlog is the track left over.
class StackedBar extends StatelessWidget {
  const StackedBar(this.counts, {super.key, this.width, this.height = 8});
  final WorkCounts counts;
  final double? width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final int total = counts.total;
    final List<(int, Color)> parts = [
      (counts.done, LivePalette.ink),
      (counts.review, WorkPalette.runDot),
      (counts.doing, WorkPalette.runLight),
      (counts.todo, WorkPalette.todoBar),
    ];
    return Semantics(
      label: '${counts.done} of $total done',
      child: SizedBox(
        width: width,
        height: height,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(height / 2),
          child: LayoutBuilder(
            builder: (context, c) => Container(
              color: WorkPalette.track,
              child: Row(children: [for (final (n, color) in parts) if (n > 0 && total > 0) Container(width: c.maxWidth * n / total, color: color)]),
            ),
          ),
        ),
      ),
    );
  }
}

/// A filter chip on the Work boards: on, tonal and bold; off, outlined. Team chips carry their dot.
class WorkFilterChip extends StatelessWidget {
  const WorkFilterChip({super.key, required this.label, required this.on, required this.onTap, this.dot});
  final String label;
  final bool on;
  final VoidCallback onTap;
  final Color? dot;

  @override
  Widget build(BuildContext context) => Material(
        color: on ? LivePalette.tonal : LivePalette.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(EstateShape.control), side: on ? BorderSide.none : const BorderSide(color: LivePalette.border)),
        child: InkWell(
          borderRadius: BorderRadius.circular(EstateShape.control),
          onTap: onTap,
          child: Container(
            height: 32,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: [
                if (dot != null) Dot(dot!),
                Text(label, style: workSans(13, color: on ? LivePalette.ink : WorkPalette.soft, weight: on ? FontWeight.w600 : FontWeight.w500)),
              ],
            ),
          ),
        ),
      );
}

/// Who works an issue: their dot and name.
class Assignee extends StatelessWidget {
  const Assignee(this.who, {super.key, this.size = 11});
  final String who;
  final double size;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 5,
        children: [Dot(WorkPalette.assigneeDot(who), size: 7), Flexible(child: Text(who, maxLines: 1, overflow: TextOverflow.ellipsis, style: workMono(size, color: LivePalette.muted)))],
      );
}

/// A question's answers as numbered buttons. Compact on the board (32 high); roomy on a phone (48).
class AskOptions extends StatelessWidget {
  const AskOptions({super.key, required this.ask, required this.onPick, this.roomy = false, this.enabled = true});
  final WorkAsk ask;
  final void Function(int option) onPick;
  final bool roomy;
  final bool enabled;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: roomy ? 8 : 6,
        children: [
          for (final (i, o) in ask.options.indexed)
            Material(
              color: LivePalette.paper,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(roomy ? 14 : 8), side: BorderSide(color: roomy ? LivePalette.border : LivePalette.hair)),
              child: InkWell(
                borderRadius: BorderRadius.circular(roomy ? 14 : 8),
                onTap: enabled ? () => onPick(i) : null,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: roomy ? 48 : 32),
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: roomy ? 14 : 8, vertical: 4),
                    child: Row(
                      spacing: roomy ? 10 : 8,
                      children: [
                        Container(
                          width: roomy ? 24 : 18,
                          height: roomy ? 24 : 18,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: LivePalette.quiet, borderRadius: BorderRadius.circular(roomy ? 7 : 5)),
                          child: Text('${i + 1}', style: workMono(roomy ? 12 : 11, color: LivePalette.ink)),
                        ),
                        Expanded(child: Text(o, style: workSans(roomy ? 15 : 12, height: 1.3))),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
}

/// A pill-shaped outlined button: the boards' "Board", "Inbox", "Teams".
class PillButton extends StatelessWidget {
  const PillButton({super.key, required this.label, required this.onTap, this.tooltip, this.trailing, this.leading, this.filled = false});
  final String label;
  final VoidCallback? onTap;
  final String? tooltip;
  final Widget? trailing;
  final Widget? leading;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final Widget body = Material(
      color: filled ? LivePalette.ink : LivePalette.white,
      shape: RoundedRectangleBorder(borderRadius: EstateShape.controlRadius, side: filled ? BorderSide.none : const BorderSide(color: LivePalette.border)),
      child: InkWell(
        customBorder: EstateShape.controlBorder,
        onTap: onTap,
        child: Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              ?leading,
              Text(label, style: workSans(13, weight: FontWeight.w500, color: filled ? LivePalette.paper : LivePalette.ink)),
              ?trailing,
            ],
          ),
        ),
      ),
    );
    return tooltip == null ? body : Tooltip(message: tooltip!, child: body);
  }
}

/// Dollars as the boards print them: "$0.42".
String dollars(double v) => '\$${v.toStringAsFixed(2)}';
