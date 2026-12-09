import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/estate_theme.dart';

/// The right rail's frame: paper, a 10 px radius, the board's padding.
class PanelFrame extends StatelessWidget {
  const PanelFrame({super.key, required this.label, required this.children, this.footer});
  final String label;
  final List<Widget> children;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final EstateColors colors = context.estate;
    return Semantics(
      label: label,
      container: true,
      child: Container(
        decoration: BoxDecoration(color: colors.paper, border: Border.all(color: colors.border), borderRadius: BorderRadius.circular(EstateShape.card)),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: ListView(padding: const EdgeInsets.all(10), children: children)),
            ?footer,
          ],
        ),
      ),
    );
  }
}

/// The panel head: kicker in the accent, name in Newsreader 22, lines.
class PanelHead extends StatelessWidget {
  const PanelHead({super.key, required this.kicker, required this.name, this.lines = const [], this.trailing});
  final String kicker;
  final String name;
  final List<Widget> lines;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.only(bottom: 8),
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: context.estate.hairline))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 3,
        children: [
          Text(kicker, style: text.labelSmall!.copyWith(color: scheme.primary)),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(child: Text(name, style: GoogleFonts.newsreader(fontSize: 22, height: 1.15, fontWeight: FontWeight.w500, color: scheme.onSurface))),
              ?trailing,
            ],
          ),
          ...lines,
        ],
      ),
    );
  }
}

/// A runner caption inside a panel.
class PanelCaption extends StatelessWidget {
  const PanelCaption(this.text, {super.key, this.color, this.top = 10});
  final String text;
  final Color? color;
  final double top;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: top, bottom: 5),
      child: Text(text, style: Theme.of(context).textTheme.labelSmall!.copyWith(color: color)),
    );
  }
}

/// A stat: caption over a mono value, with an optional delta line.
class Stat extends StatelessWidget {
  const Stat({super.key, required this.caption, required this.value, this.delta, this.accent = false, this.size = 15});
  final String caption;
  final String value;
  final String? delta;
  final bool accent;
  final double size;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(caption, style: Theme.of(context).textTheme.labelSmall!.copyWith(fontSize: 8)),
        Text(value, style: GoogleFonts.ibmPlexMono(fontSize: size, fontWeight: FontWeight.w500, color: accent ? scheme.primary : scheme.onSurface, fontFeatures: const [FontFeature.tabularFigures()])),
        if (delta != null) Text(delta!, style: GoogleFonts.ibmPlexMono(fontSize: 9, color: const Color(0xFF8A857C))),
      ],
    );
  }
}

/// A small mono chip that selects something ("↑ web-svc").
class LinkChip extends StatelessWidget {
  const LinkChip(this.text, {super.key, this.onPressed});
  final String text;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final EstateColors colors = context.estate;
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 28),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        side: BorderSide(color: colors.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(EstateShape.control)),
        textStyle: GoogleFonts.ibmPlexMono(fontSize: 10.5),
      ),
      child: Text(text, softWrap: false),
    );
  }
}

/// The board's primary button: ink fill, paper text.
class InkButton extends StatelessWidget {
  const InkButton(this.text, {super.key, this.onPressed, this.minHeight = 32, this.accent = false, this.outline = false});
  final String text;
  final VoidCallback? onPressed;
  final double minHeight;
  final bool accent;
  final bool outline;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final Color fill = accent ? scheme.primary : scheme.onSurface;
    if (outline) {
      return OutlinedButton(onPressed: onPressed, style: OutlinedButton.styleFrom(minimumSize: Size(0, minHeight), padding: const EdgeInsets.symmetric(horizontal: 8), side: BorderSide(color: fill), foregroundColor: fill), child: FittedBox(fit: BoxFit.scaleDown, child: Text(text)));
    }
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(backgroundColor: fill, foregroundColor: scheme.surface, minimumSize: Size(0, minHeight), padding: const EdgeInsets.symmetric(horizontal: 8)),
      child: FittedBox(fit: BoxFit.scaleDown, child: Text(text)),
    );
  }
}

/// A secondary button: white with the control border.
class PaperButton extends StatelessWidget {
  const PaperButton(this.text, {super.key, this.onPressed, this.minHeight = 30, this.tooltip, this.alignLeft = false});
  final String text;
  final VoidCallback? onPressed;
  final double minHeight;
  final String? tooltip;
  final bool alignLeft;

  @override
  Widget build(BuildContext context) {
    final EstateColors colors = context.estate;
    final Widget button = OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        minimumSize: Size(0, minHeight),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        side: BorderSide(color: onPressed == null ? colors.hairline : colors.border),
        disabledBackgroundColor: const Color(0xFFF3F0EA),
        disabledForegroundColor: const Color(0xFF9A958B),
        alignment: alignLeft ? Alignment.centerLeft : Alignment.center,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: const TextStyle(fontSize: 11.5),
      ),
      child: FittedBox(fit: BoxFit.scaleDown, child: Text(text)),
    );
    return tooltip == null ? button : Tooltip(message: tooltip!, child: button);
  }
}

/// The panel's action footer: a 2 px ink rule on top.
class ActionFooter extends StatelessWidget {
  const ActionFooter({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: Theme.of(context).colorScheme.onSurface, width: 2))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 6, children: children),
    );
  }
}
