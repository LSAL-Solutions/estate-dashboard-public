import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/estate_theme.dart';
import '../console_state.dart';
import '../model/estate_data.dart';

/// "SOURCES 8/9": reads from your tools, writes only through pull requests.
class SourcesPopover extends StatelessWidget {
  const SourcesPopover({super.key});

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final EstateColors colors = context.estate;
    final TextTheme text = Theme.of(context).textTheme;
    return _Popover(
      label: 'Connected sources',
      width: 400,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('READS FROM YOUR TOOLS · WRITES ONLY THROUGH PULL REQUESTS', style: text.labelSmall),
          const SizedBox(height: 8),
          for (final s in EstateData.sources)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  SizedBox(width: 12, child: Text(s.connected ? '●' : '○', style: TextStyle(fontSize: 9, color: s.connected ? scheme.onSurface : colors.mutedInk))),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(s.name, style: const TextStyle(fontSize: 12.5)),
                        Text('${s.scope} · ${s.sync}', style: TextStyle(fontSize: 10.5, color: colors.mutedInk)),
                      ],
                    ),
                  ),
                  Text(s.mode, style: GoogleFonts.ibmPlexMono(fontSize: 9, fontWeight: FontWeight.w500, color: s.mode.startsWith('WRITES') ? scheme.primary : colors.mutedInk)),
                ],
              ),
            ),
          // The on-call line is the board's; live, the rows above say what is read.
          if (!EstateData.isLive) ...[
            const SizedBox(height: 8),
            Text('On call now: M. Chen · next: you from 18:00. Every panel links out to the tool that owns the data. Connections here are simulated.', style: TextStyle(fontSize: 11, height: 1.4, color: colors.mutedInk)),
          ],
        ],
      ),
    );
  }
}

/// "Share": the permalink — scope, time, layers, lens, selection.
class SharePopover extends StatefulWidget {
  const SharePopover({super.key});

  @override
  State<SharePopover> createState() => _SharePopoverState();
}

class _SharePopoverState extends State<SharePopover> {
  bool _copied = false;

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final EstateColors colors = context.estate;
    final TextTheme text = Theme.of(context).textTheme;
    return _Popover(
      label: 'Permalink',
      width: 360,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('PERMALINK · SCOPE, TIME, LAYERS, LENS, SELECTION', style: text.labelSmall),
          const SizedBox(height: 8),
          SelectableText(state.permalink, style: GoogleFonts.ibmPlexMono(fontSize: 10.5, color: scheme.onSurface)),
          const SizedBox(height: 10),
          Row(
            spacing: 8,
            children: [
              FilledButton(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: state.permalink));
                  if (mounted) setState(() => _copied = true);
                },
                style: FilledButton.styleFrom(backgroundColor: scheme.onSurface, foregroundColor: scheme.surface),
                child: Text(_copied ? 'Copied' : 'Copy link'),
              ),
              OutlinedButton(onPressed: state.toggleShare, style: OutlinedButton.styleFrom(side: BorderSide(color: colors.border)), child: const Text('Close')),
            ],
          ),
        ],
      ),
    );
  }
}

class _Popover extends StatelessWidget {
  const _Popover({required this.label, required this.width, required this.child});
  final String label;
  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final EstateColors colors = context.estate;
    return Semantics(
      label: label,
      container: true,
      child: Material(
        color: colors.paper,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(EstateShape.card), side: BorderSide(color: colors.border)),
        elevation: 4,
        shadowColor: Colors.black38,
        surfaceTintColor: Colors.transparent,
        child: SizedBox(width: width, child: Padding(padding: const EdgeInsets.all(12), child: child)),
      ),
    );
  }
}

/// The toast: ink background, paper text, a dismiss ✕.
class Toast extends StatelessWidget {
  const Toast({super.key, required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Semantics(
      liveRegion: true,
      child: Material(
        color: scheme.onSurface,
        borderRadius: BorderRadius.circular(EstateShape.control),
        elevation: 4,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 8,
            children: [
              Text(text, style: TextStyle(fontSize: 12, color: scheme.surface)),
              if (state.toastAction case (final String label, final VoidCallback act))
                TextButton(
                  onPressed: act,
                  style: TextButton.styleFrom(foregroundColor: const Color(0xFFA9C7E8), visualDensity: VisualDensity.compact, textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                  child: Text(label),
                ),
              IconButton(tooltip: 'Dismiss', onPressed: state.dismissToast, icon: Icon(Icons.close, size: 14, color: scheme.surface), visualDensity: VisualDensity.compact),
            ],
          ),
        ),
      ),
    );
  }
}
