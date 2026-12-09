import 'package:material_ui/material_ui.dart';

import '../../theme/estate_theme.dart';
import '../console_state.dart';
import '../frame/live_frame.dart';
import '../live/palette.dart';
import '../overlays/briefing.dart';
import '../overlays/popovers.dart';
import '../views/estate_live.dart';
import '../work/work_palette.dart';
import '../work/work_widgets.dart';
import 'browser.dart' as browser;
import 'visit_tour.dart';

/// The visitor's page (`/visit/`, the live résumé's embed): the real estate, read-only. A slim
/// header says whose estate it is and that the visitor reads it as estate-visitor; then the map
/// and the pane beside it, as the owner sees them minus every control that changes anything; the
/// "since you left" briefing over it on `#/since`; the guided tour over everything. With `embed=1`
/// (the résumé's stage) there is no header and no tour, only the estate.
class VisitFrame extends StatelessWidget {
  const VisitFrame({super.key});

  static const double headerHeight = 64;
  static final GlobalKey chipKey = GlobalKey(debugLabel: 'visitor chip');

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    return LayoutBuilder(builder: (context, c) {
      final double w = c.maxWidth, h = c.maxHeight;
      final bool phone = w < 600;
      final double margin = phone || state.embed ? 12 : 24;
      final double top = state.embed ? margin : headerHeight;
      final double sw = LiveFrame.supportingWidth(w);
      // where the pane is a sheet over the map (a phone), a tour step about the map closes it
      final int? at = state.tourStep;
      if (sw == 0 && at != null && tourSteps[at].anchor == TourAnchor.map && state.paneOpen) {
        WidgetsBinding.instance.addPostFrameCallback((_) => state.closePane());
      }
      final Rect body = Rect.fromLTRB(margin, top, w - margin, h - margin);
      final bool beside = state.paneOpen && sw > 0;
      final Rect map = beside ? Rect.fromLTRB(body.left, body.top, body.right - sw - LiveFrame.margin, body.bottom) : body;
      final Rect? pane = beside ? Rect.fromLTRB(body.right - sw, body.top, body.right, body.bottom) : (state.paneOpen ? Rect.fromLTRB(0, h * 0.35, w, h) : null);
      Rect? chip() {
        final RenderBox? me = context.findRenderObject() as RenderBox?;
        final RenderBox? box = chipKey.currentContext?.findRenderObject() as RenderBox?;
        if (me == null || box == null || !box.attached || !box.hasSize) return null;
        return box.localToGlobal(Offset.zero, ancestor: me) & box.size;
      }

      return ColoredBox(
        color: LivePalette.paper,
        child: Stack(
          children: [
            Positioned.fill(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!state.embed) SizedBox(height: headerHeight, child: _Header(phone: phone)),
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(margin, state.embed ? margin : 0, margin, margin),
                      // never the board's fixtures to a visitor: the real estate, or why there is none yet
                      child: state.isLive ? EstateLive(supportingWidth: sw) : _Waiting(error: state.liveError),
                    ),
                  ),
                ],
              ),
            ),
            if (state.briefing) Positioned.fromRect(rect: body, child: const Briefing()),
            if (state.visitEnded) const Positioned(left: 0, right: 0, top: 8, child: Center(child: _Ended())),
            if (state.toast != null) Positioned(top: 8, left: 0, right: 0, child: Center(child: Toast(text: state.toast!))),
            if (state.tourStep != null && !state.embed)
              Positioned.fill(
                child: TourLayer(rects: {
                  TourAnchor.map: map,
                  TourAnchor.pane: ?pane,
                  TourAnchor.briefing: body,
                  TourAnchor.chip: ?chip(),
                }),
              ),
          ],
        ),
      );
    });
  }
}

/// Whose estate, that it is live and read-only, the tour, and the way back.
class _Header extends StatelessWidget {
  const _Header({required this.phone});
  final bool phone;

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final Uri? back = state.tourEntry?.back;
    final Widget chip = Tooltip(
      key: VisitFrame.chipKey,
      message: 'You read this estate as the Kubernetes account estate-visitor: RBAC lets it read states and counts in the visible namespaces and nothing in the private ones. No Secrets, ConfigMaps or logs, and no writes.',
      child: StatePill(phone ? 'READ-ONLY' : 'VISITOR · READ-ONLY', fg: LivePalette.inkSoft, bg: LivePalette.quiet, dot: WorkPalette.passDot, height: 24, size: 10.5),
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(phone ? 12 : 24, 10, phone ? 8 : 24, 6),
      child: Row(
        spacing: 12,
        children: [
          Flexible(child: Text(phone ? 'Estate' : 'Leo’s estate · live', maxLines: 1, overflow: TextOverflow.ellipsis, style: workSerif(phone ? 22 : 26))),
          chip,
          const Spacer(),
          IconButton(
            tooltip: 'Since you left',
            isSelected: state.briefing,
            onPressed: () => state.briefing ? state.go(null) : state.toggleBriefing(),
            icon: const Icon(Icons.wb_twilight_outlined),
          ),
          if (state.tourStep == null)
            FilledButton.icon(
              key: const ValueKey('visit-tour'),
              style: FilledButton.styleFrom(backgroundColor: LivePalette.ink, foregroundColor: LivePalette.white, minimumSize: const Size(0, 40)),
              onPressed: () => state.startTour(),
              icon: const Icon(Icons.play_arrow, size: 18),
              label: Text(phone ? 'Tour' : 'Take the tour'),
            ),
          if (back != null && !phone)
            TextButton(onPressed: () => browser.leave(back), child: Text('Back to ${state.tourEntry?.fromWords ?? 'where you were'}')),
        ],
      ),
    );
  }
}

/// The visit's pass ran out: what to do.
class _Ended extends StatelessWidget {
  const _Ended();

  @override
  Widget build(BuildContext context) => Material(
        color: LivePalette.ink,
        shape: EstateShape.controlBorder,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          child: Text('This visit’s pass has ended. Reload the page you came from to look again.', style: workSans(13.5, color: LivePalette.white, weight: FontWeight.w500)),
        ),
      );
}

/// Before the estate's first answer: reading it, or (when the reads fail) that it is not answering.
class _Waiting extends StatelessWidget {
  const _Waiting({this.error});
  final String? error;

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(color: LivePalette.white, borderRadius: BorderRadius.circular(EstateShape.pane)),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 10,
          children: [
            if (error == null) const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 2.5, color: LivePalette.ink)),
            Text(error == null ? 'Reading the estate…' : 'The estate isn’t answering right now.', textAlign: TextAlign.center, style: workSerif(24, height: 1.25)),
            if (error != null) Text('It reads again on its own every few seconds.', textAlign: TextAlign.center, style: workSans(13.5, color: LivePalette.muted)),
          ],
        ),
      );
}
