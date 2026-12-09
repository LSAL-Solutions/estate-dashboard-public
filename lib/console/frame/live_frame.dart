import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/estate_theme.dart';
import '../analyst/analyst_sheet.dart';
import '../changes_tray.dart';
import '../console_state.dart';
import '../live/palette.dart';
import '../model/deploys.dart';
import '../model/estate_data.dart';
import '../overlays/briefing.dart';
import '../overlays/composer.dart';
import '../overlays/deploy_sheet.dart';
import '../overlays/editors.dart';
import '../overlays/popovers.dart';
import '../overlays/quick_change_sheet.dart';
import '../views/agents_live.dart';
import '../views/data_live.dart';
import '../views/delivery_live.dart';
import '../views/estate_live.dart';
import '../views/models_live.dart';
import '../views/platform_live.dart';
import '../views/schedules_live.dart';
import '../work/new_work.dart';
import '../work/work_live.dart';
import 'key_sheet.dart';

/// The console's frame, by M3's window size classes: a navigation rail (an Ask FAB at its top,
/// the destinations, the key at its foot), a top app bar, and the body as a primary pane with a
/// supporting pane beside it. The panes take M3's 24 dp margins and spacer. Below the expanded
/// width the supporting pane closes into a side sheet. The board's overlays (the brief, the
/// composer, quick changes, code and policy views, the tray, toasts) sit over it as before.
class LiveFrame extends StatelessWidget {
  const LiveFrame({super.key});

  static const double railWidth = 88;
  static const double topBarHeight = 72;
  static const double margin = 24;

  /// The supporting pane's width at a window width.
  static double supportingWidth(double width) => width >= 1200 ? 392 : width >= 840 ? 336 : 0;

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    return LayoutBuilder(builder: (context, constraints) {
      final double w = constraints.maxWidth;
      final double sw = supportingWidth(w);
      final bool rail = w >= 600;
      final double left = rail ? railWidth : 0;
      final Rect primary = Rect.fromLTRB(left + (rail ? 0 : 12), topBarHeight, w - margin - (sw > 0 ? sw + margin : 0), constraints.maxHeight - margin);
      // the analyst opens over the supporting pane; without one, as a sheet from the bottom
      final double h = constraints.maxHeight;
      final Rect analyst = sw > 0 ? Rect.fromLTRB(w - margin - sw, topBarHeight, w - margin, h - margin) : Rect.fromLTRB(12, h * 0.22 > topBarHeight ? h * 0.22 : topBarHeight, w - 12, h - (rail ? 12 : 92));
      return ColoredBox(
        color: LivePalette.paper,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (rail) const SizedBox(width: railWidth, child: _Rail()),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(height: topBarHeight, child: _TopBar(compact: w < 840)),
                        Expanded(
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(rail ? 0 : 12, 0, rail ? margin : 12, rail ? margin : 92),
                            child: _Body(supportingWidth: sw),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            // the analyst over the panes; the board's menus, sheets and tray float above it
            // (not on Work: there the pane is the board's chat or an issue's thread, where work is added)
            if (state.view != ConsoleView.work) Positioned.fill(child: AnalystLayer(target: analyst)),
            if (!rail) const Positioned(left: 0, right: 0, bottom: 0, child: _BottomBar()),
            // the board's overlays, over the panes (the Logs editor is not one: it docks under the
            // map inside the Estate pane, so the map stays in view while a log is read)
            if (state.composer) Positioned(left: primary.center.dx - 296, bottom: margin + 4, child: const ComposerPanel()),
            if (state.form != null) Positioned(right: margin, top: topBarHeight, bottom: margin, child: QuickChangeSheet(key: ValueKey(state.form!.key), form: state.form!)),
            if (state.deployOpen) Positioned(right: margin, top: topBarHeight, bottom: margin, child: const DeploySheet()),
            if (state.codeFor != null) Positioned.fromRect(rect: primary, child: CodeView(change: state.codeFor!)),
            if (state.codeForPr != null) Positioned.fromRect(rect: primary, child: PrCodeView(key: ValueKey(state.codeForPr!.id), pr: state.codeForPr!)),
            if (state.policy != null) Positioned.fromRect(rect: primary, child: PolicyEditor(key: ValueKey(state.policy!.name), policy: state.policy!)),
            if (state.trayOpen) const Positioned(right: margin, top: topBarHeight - 6, child: ChangesTray()),
            if (state.sourcesOpen) const Positioned(right: margin, top: topBarHeight - 6, child: SourcesPopover()),
            if (state.shareOpen) const Positioned(right: margin, top: topBarHeight - 6, child: SharePopover()),
            if (state.briefing) Positioned(left: left + (rail ? 0 : 12), top: topBarHeight, right: rail ? margin : 12, bottom: rail ? margin : 92, child: const Briefing()),
            if (state.postmortem) Positioned(left: primary.left + 40, right: margin + 40, top: topBarHeight + 10, bottom: margin + 10, child: const PostmortemDraft()),
            if (state.toast != null) Positioned(top: 8, left: 0, right: 0, child: Center(child: Toast(text: state.toast!))),
          ],
        ),
      );
    });
  }
}

/// The body: each destination's panes.
class _Body extends StatelessWidget {
  const _Body({required this.supportingWidth});
  final double supportingWidth;

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 260),
      switchInCurve: Easing.emphasizedDecelerate,
      switchOutCurve: Easing.emphasizedAccelerate,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(position: Tween(begin: const Offset(0, 0.015), end: Offset.zero).animate(animation), child: child),
      ),
      child: KeyedSubtree(
        key: ValueKey(state.view),
        child: switch (state.view) {
          ConsoleView.estate => EstateLive(supportingWidth: supportingWidth),
          ConsoleView.work => WorkLive(supportingWidth: supportingWidth),
          ConsoleView.delivery => DeliveryLive(supportingWidth: supportingWidth),
          ConsoleView.data => DataLive(supportingWidth: supportingWidth),
          ConsoleView.schedules => SchedulesLive(supportingWidth: supportingWidth),
          ConsoleView.platform => PlatformLive(supportingWidth: supportingWidth),
          ConsoleView.agents => AgentsLive(supportingWidth: supportingWidth),
          ConsoleView.models => ModelsLive(supportingWidth: supportingWidth),
        },
      ),
    );
  }
}

/// Two panes: the primary (white, extra-large corners) and the supporting pane beside it.
class TwoPanes extends StatelessWidget {
  const TwoPanes({super.key, required this.primary, this.supporting, required this.supportingWidth, this.open = true});
  final Widget primary;
  final Widget? supporting;
  final double supportingWidth;

  /// Closed, the supporting pane folds away and the primary takes the width; open again, it
  /// returns into the same space (spatial spring's easing stand-in: emphasized, 420 ms).
  final bool open;

  static BoxDecoration get primaryDecoration => BoxDecoration(
        color: LivePalette.white,
        borderRadius: BorderRadius.circular(EstateShape.pane),
        border: Border.all(color: const Color(0xFFEBE7E0)),
      );

  static BoxDecoration get supportingDecoration => BoxDecoration(color: LivePalette.low, borderRadius: BorderRadius.circular(EstateShape.pane));

  @override
  Widget build(BuildContext context) {
    final bool show = supporting != null && supportingWidth > 0;
    // no room beside the primary: the pane is a modal bottom sheet over it, gone when closed
    // (the Details button brings it back; a selection opens it)
    if (supporting != null && supportingWidth <= 0) {
      return Stack(
        children: [
          Positioned.fill(child: Container(decoration: primaryDecoration, clipBehavior: Clip.antiAlias, child: primary)),
          Positioned.fill(child: _CompactSheet(open: open, child: supporting!)),
        ],
      );
    }
    return TweenAnimationBuilder<double>(
      tween: Tween(end: show && open ? 1 : 0),
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 420),
      curve: Easing.emphasizedDecelerate,
      builder: (context, v, _) => Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: Container(decoration: primaryDecoration, clipBehavior: Clip.antiAlias, child: primary)),
          if (show && v > 0.001) ...[
            SizedBox(width: LiveFrame.margin * v),
            SizedBox(
              width: supportingWidth * v,
              child: ClipRect(
                child: OverflowBox(
                  alignment: Alignment.centerLeft,
                  minWidth: supportingWidth,
                  maxWidth: supportingWidth,
                  child: Opacity(opacity: v.clamp(0.0, 1.0), child: Container(decoration: supportingDecoration, clipBehavior: Clip.antiAlias, child: supporting)),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The supporting pane on a window too narrow to set it beside the primary: an M3 modal bottom
/// sheet. Closed, it is gone; open, it rises over a scrim to most of the height. A drag on its
/// handle resizes it, or closes it when pulled down far enough; a tap on the scrim closes it.
class _CompactSheet extends StatefulWidget {
  const _CompactSheet({required this.open, required this.child});
  final bool open;
  final Widget child;

  @override
  State<_CompactSheet> createState() => _CompactSheetState();
}

class _CompactSheetState extends State<_CompactSheet> {
  /// The open height as a share of the room; a drag that lets go sets it.
  double _rest = 0.72;

  /// The height while a finger holds the handle, and the height a drag closed it from.
  double? _drag, _closing;

  @override
  void didUpdateWidget(_CompactSheet old) {
    super.didUpdateWidget(old);
    if (widget.open && !old.open) _closing = null;
  }

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final bool reduce = MediaQuery.disableAnimationsOf(context);
    return LayoutBuilder(builder: (context, c) {
      final double full = c.maxHeight * _rest;
      final double h = _drag ?? _closing ?? full;
      return Stack(
        children: [
          IgnorePointer(
            ignoring: !widget.open,
            child: AnimatedOpacity(
              opacity: widget.open ? 1 : 0,
              duration: reduce ? Duration.zero : const Duration(milliseconds: 220),
              child: GestureDetector(
                onTap: state.closePane,
                child: Semantics(label: 'Close the details', button: true, child: const ColoredBox(color: Color(0x3D000000), child: SizedBox.expand())),
              ),
            ),
          ),
          AnimatedPositioned(
            duration: _drag != null || reduce ? Duration.zero : const Duration(milliseconds: 360),
            curve: Easing.emphasizedDecelerate,
            left: 0,
            right: 0,
            bottom: widget.open ? 0 : -(h + 24),
            height: h,
            child: Material(
              color: LivePalette.low,
              elevation: 3,
              shadowColor: Colors.black38,
              surfaceTintColor: Colors.transparent,
              shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(EstateShape.pane))),
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    button: true,
                    label: 'Drag to resize the details, or down to close them',
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onVerticalDragUpdate: (d) => setState(() => _drag = ((_drag ?? h) - d.delta.dy).clamp(0.0, c.maxHeight * 0.94)),
                      onVerticalDragEnd: (d) {
                        final double now = _drag ?? h;
                        final double v = d.primaryVelocity ?? 0;
                        setState(() {
                          _drag = null;
                          if (v > 700 || now < c.maxHeight * 0.3) {
                            _closing = now;
                            state.closePane();
                          } else {
                            _rest = (now / c.maxHeight).clamp(0.4, 0.94);
                          }
                        });
                      },
                      child: SizedBox(height: 28, child: Center(child: Container(width: 32, height: 4, decoration: BoxDecoration(color: LivePalette.outline, borderRadius: BorderRadius.circular(EstateShape.bar))))),
                    ),
                  ),
                  Expanded(child: widget.child),
                ],
              ),
            ),
          ),
        ],
      );
    });
  }
}

/// Brings the supporting pane back once it is closed. Where the pane is a sheet (narrow
/// windows) it is a labelled button, since a bare icon is easy to miss; wider, an icon.
class PaneButton extends StatelessWidget {
  const PaneButton({super.key});

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    if (LiveFrame.supportingWidth(MediaQuery.sizeOf(context).width) <= 0) {
      return FilledButton.tonalIcon(
        style: FilledButton.styleFrom(backgroundColor: LivePalette.seaContainer, foregroundColor: LivePalette.onSeaContainer, minimumSize: const Size(0, 40), padding: const EdgeInsets.symmetric(horizontal: 14)),
        onPressed: state.openPane,
        icon: const Icon(Icons.expand_less, size: 20),
        label: const Text('Details'),
      );
    }
    return IconButton.filledTonal(
      tooltip: 'Show the details pane',
      style: IconButton.styleFrom(backgroundColor: LivePalette.tonal, foregroundColor: LivePalette.ink),
      onPressed: state.openPane,
      icon: const Icon(Icons.view_sidebar_outlined),
    );
  }
}

/// A destination's icon with its badge: Estate counts the alerts; Work counts what waits on you
/// (questions and inbox arrivals); Delivery carries a dot while a deploy moves (sea) or after one
/// failed (ember).
Widget _badged(ConsoleState state, ConsoleView v, Widget icon) {
  if (v == ConsoleView.estate && state.alertCount > 0) return Badge.count(count: state.alertCount, backgroundColor: LivePalette.ember, child: icon);
  if (v == ConsoleView.work) {
    final int waiting = state.work.asks.length + state.work.inbox.length;
    if (waiting > 0) return Badge.count(count: waiting, backgroundColor: LivePalette.ember, child: icon);
  }
  if (v == ConsoleView.schedules && state.scheduleBoard != null && state.scheduleBoard!.failing > 0) {
    return Badge(smallSize: 9, backgroundColor: LivePalette.ember, child: icon);
  }
  if (v == ConsoleView.delivery) {
    final DeployWatch? d = state.leadDeploy;
    if (d != null && (d.active || d.phase == DeployPhase.failed)) return Badge(smallSize: 9, backgroundColor: d.active ? LivePalette.sea : LivePalette.ember, child: icon);
  }
  return icon;
}

/// The deploy under way (or just ended), on every page: what, where, the phase; a tap opens it.
class _DeployChip extends StatelessWidget {
  const _DeployChip({required this.deploy, required this.short});
  final DeployWatch deploy;
  final bool short;

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final bool failed = deploy.phase == DeployPhase.failed, done = deploy.phase == DeployPhase.done;
    final Color fg = failed ? LivePalette.emberDeep : LivePalette.onSeaContainer;
    final int more = state.activeDeploys.length - (deploy.active ? 1 : 0);
    final String words = short ? deploy.phase.label.toUpperCase() : '${deploy.phase.label.toUpperCase()} · ${deploy.title}${more > 0 ? ' · +$more' : ''}';
    return ActionChip(
      avatar: deploy.active
          ? SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: fg))
          : Icon(failed ? Icons.error_outline : Icons.check_circle_outline, size: 18, color: fg),
      label: Text(words, style: GoogleFonts.ibmPlexMono(fontSize: 11, fontWeight: FontWeight.w500, color: fg)),
      backgroundColor: failed ? LivePalette.emberContainer : done ? LivePalette.quiet : LivePalette.seaContainer,
      side: BorderSide.none,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(EstateShape.control)),
      tooltip: '${deploy.phase.label}: ${deploy.run.name} ${deploy.run.sha7} into ${deploy.target.namespace} · open it on Delivery',
      onPressed: () => state.openDeploy(deploy.run.key),
    );
  }
}

// ---- the navigation rail ----

class _Rail extends StatelessWidget {
  const _Rail();

  static const List<(ConsoleView, IconData, IconData)> _destinations = [
    (ConsoleView.estate, Icons.hub_outlined, Icons.hub),
    (ConsoleView.work, Icons.view_kanban_outlined, Icons.view_kanban),
    (ConsoleView.delivery, Icons.move_down_outlined, Icons.move_down),
    (ConsoleView.platform, Icons.layers_outlined, Icons.layers),
    (ConsoleView.agents, Icons.smart_toy_outlined, Icons.smart_toy),
    (ConsoleView.models, Icons.memory_outlined, Icons.memory),
    (ConsoleView.data, Icons.storage_outlined, Icons.storage),
    (ConsoleView.schedules, Icons.schedule_outlined, Icons.schedule),
  ];

  /// Below this window height the rail labels only the chosen destination (and the key drops its
  /// word), so eight destinations, the Ask button and the key fit without scrolling.
  static const double shortHeight = 720;

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final bool short = MediaQuery.sizeOf(context).height < shortHeight;
    return NavigationRail(
      backgroundColor: Colors.transparent,
      minWidth: LiveFrame.railWidth,
      labelType: short ? NavigationRailLabelType.selected : NavigationRailLabelType.all,
      groupAlignment: -1,
      indicatorColor: LivePalette.tonal,
      selectedIndex: _destinations.indexWhere((d) => d.$1 == state.view),
      onDestinationSelected: (i) => state.pickView(_destinations[i].$1),
      selectedLabelTextStyle: GoogleFonts.archivo(fontSize: 12, fontWeight: FontWeight.w600, color: LivePalette.ink),
      unselectedLabelTextStyle: GoogleFonts.archivo(fontSize: 12, fontWeight: FontWeight.w500, color: LivePalette.inkSoft),
      selectedIconTheme: const IconThemeData(color: LivePalette.ink, size: 24),
      unselectedIconTheme: const IconThemeData(color: LivePalette.ink, size: 24),
      leading: Padding(
        padding: EdgeInsets.only(top: 8, bottom: short ? 8 : 18),
        child: Tooltip(
          message: 'Ask the estate',
          child: FloatingActionButton(
            heroTag: 'ask',
            elevation: 2,
            backgroundColor: LivePalette.seaContainer,
            foregroundColor: LivePalette.onSeaContainer,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(EstateShape.card)),
            onPressed: state.openComposer,
            child: const Icon(Icons.auto_awesome),
          ),
        ),
      ),
      trailingAtBottom: true,
      trailing: Padding(
        padding: EdgeInsets.only(bottom: short ? 8 : 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(tooltip: 'The key: glyphs, lines and tokens', onPressed: () => showKeySheet(context), icon: const Icon(Icons.info_outline)),
            if (!short) Text('Key', style: GoogleFonts.archivo(fontSize: 12, fontWeight: FontWeight.w500, color: LivePalette.inkSoft)),
          ],
        ),
      ),
      destinations: [
        for (final (v, icon, filled) in _destinations)
          NavigationRailDestination(
            icon: _badged(state, v, Icon(icon)),
            selectedIcon: _badged(state, v, Icon(filled)),
            label: Text(v.label),
          ),
      ],
    );
  }
}

/// Compact windows: the destinations in a navigation bar. M3 keeps a bar to five, so four
/// destinations stand on it and the rest wait under More, a sheet that lists them; More reads
/// selected while one of them is open.
class _BottomBar extends StatelessWidget {
  const _BottomBar();

  static const List<ConsoleView> onBar = [ConsoleView.estate, ConsoleView.work, ConsoleView.delivery, ConsoleView.agents];

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final List<(ConsoleView, IconData, IconData)> bar = [for (final v in onBar) _Rail._destinations.firstWhere((d) => d.$1 == v)];
    final List<(ConsoleView, IconData, IconData)> more = [for (final d in _Rail._destinations) if (!onBar.contains(d.$1)) d];
    final int at = bar.indexWhere((d) => d.$1 == state.view);
    return NavigationBar(
      backgroundColor: LivePalette.quiet,
      indicatorColor: LivePalette.tonal,
      selectedIndex: at >= 0 ? at : bar.length,
      onDestinationSelected: (i) => i < bar.length ? state.pickView(bar[i].$1) : _openMore(context, state, more),
      destinations: [
        for (final (v, icon, filled) in bar) NavigationDestination(icon: _badged(state, v, Icon(icon)), selectedIcon: _badged(state, v, Icon(filled)), label: v.label),
        const NavigationDestination(icon: Icon(Icons.more_horiz), label: 'More'),
      ],
    );
  }

  void _openMore(BuildContext context, ConsoleState state, List<(ConsoleView, IconData, IconData)> more) => showModalBottomSheet<void>(
        context: context,
        backgroundColor: LivePalette.low,
        showDragHandle: true,
        builder: (sheet) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (v, icon, filled) in more)
                ListTile(
                  leading: _badged(state, v, Icon(state.view == v ? filled : icon)),
                  title: Text(v.label),
                  selected: state.view == v,
                  selectedTileColor: LivePalette.tonal,
                  onTap: () {
                    Navigator.of(sheet).pop();
                    state.pickView(v);
                  },
                ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      );
}

// ---- the top app bar ----

class _TopBar extends StatefulWidget {
  const _TopBar({required this.compact});
  final bool compact;

  @override
  State<_TopBar> createState() => _TopBarState();
}

class _TopBarState extends State<_TopBar> {
  /// Below the wide bar the search folds into an icon; tapped, it opens across the bar.
  bool _searching = false;

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    return LayoutBuilder(builder: (context, c) {
      final double aw = c.maxWidth;
      final bool wide = aw >= 1240, mid = aw >= 900;
      final bool expanded = !wide && (_searching || state.search.isNotEmpty);
      final bool phone = aw < 600;
      return Padding(
        padding: EdgeInsets.fromLTRB(16, 0, phone ? 8 : LiveFrame.margin, 0),
        child: Row(
          spacing: phone ? 2 : 12,
          children: [
            Flexible(
              flex: 0,
              child: Text(state.view.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: GoogleFonts.newsreader(fontSize: phone ? 26 : 30, height: 1.2, fontWeight: FontWeight.w500, letterSpacing: -0.3, color: LivePalette.ink)),
            ),
            if (state.isEstate && mid && !expanded && !widget.compact)
              SegmentedButton<EstateZoom>(
                segments: const [
                  ButtonSegment(value: EstateZoom.cluster, label: Text('Cluster')),
                  ButtonSegment(value: EstateZoom.namespace, label: Text('Namespace')),
                  ButtonSegment(value: EstateZoom.pod, label: Text('Pod')),
                ],
                selected: {state.zoom},
                onSelectionChanged: (s) => state.zoomTo(s.first),
              ),
            if (expanded)
              Expanded(
                child: _Search(
                  autofocus: _searching,
                  onClose: () => setState(() => _searching = false),
                ),
              )
            else if (wide)
              // the search takes up to 340 and gives way before anything else does
              Expanded(child: Align(alignment: Alignment.centerRight, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 340), child: const _Search())))
            else
              const Spacer(),
            if (!wide && !expanded) IconButton(tooltip: 'Find a service, pod or IP', onPressed: () => setState(() => _searching = true), icon: const Icon(Icons.search)),
            if (phone) _Pulse(color: state.staleReason != null ? LivePalette.brass : LivePalette.ink, active: state.isLive && state.staleReason == null) else _LiveChip(state: state, short: !wide),
            if (mid && !widget.compact) _NewMenu(state: state),
            _BadgeButton(icon: Icons.merge_type, tooltip: state.trayLabel, count: state.isLive ? EstateData.prs.length : state.changes.length, selected: state.trayOpen, onPressed: state.toggleTray),
            _BadgeButton(icon: Icons.notifications_outlined, tooltip: 'Since you left · ${state.needsCount} need you', count: state.needsCount, selected: state.briefing, onPressed: state.toggleBriefing, alert: state.needsCount > 0),
            if (state.leadDeploy case final DeployWatch d) _DeployChip(deploy: d, short: !wide),
            if (state.alertCount > 0)
              // the analyst grows out of this chip
              ActionChip(
                key: AnalystAnchor.chip,
                avatar: const Icon(Icons.error_outline, size: 18, color: LivePalette.emberDeep),
                label: Text(state.alertChip, style: GoogleFonts.ibmPlexMono(fontSize: 11, fontWeight: FontWeight.w500, color: LivePalette.emberDeep)),
                backgroundColor: LivePalette.emberContainer,
                side: BorderSide.none,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(EstateShape.control)),
                tooltip: 'Open the analyst on the alert',
                onPressed: state.openLeadAnalyst,
              ),
            if (wide)
              Tooltip(
                message: 'Connected sources',
                child: TextButton(onPressed: state.toggleSources, style: TextButton.styleFrom(foregroundColor: LivePalette.ink, textStyle: GoogleFonts.ibmPlexMono(fontSize: 11, fontWeight: FontWeight.w500, letterSpacing: 0.4)), child: Text(state.sourcesChip)),
              ),
            if (!state.isLive && mid) FilledButton(onPressed: state.toggleShare, style: FilledButton.styleFrom(backgroundColor: LivePalette.ink), child: const Text('Share')),
          ],
        ),
      );
    });
  }
}

class _LiveChip extends StatelessWidget {
  const _LiveChip({required this.state, this.short = false});
  final ConsoleState state;

  /// The time alone (or STALE): the narrow bar's form.
  final bool short;

  @override
  Widget build(BuildContext context) {
    final String? stale = state.staleReason;
    final bool live = state.isLive;
    final String at = live ? clockWords(EstateData.current.at, seconds: true) : '';
    final String words = !live ? 'FIXTURES' : stale != null ? 'STALE' : short ? at : 'LIVE · READ $at';
    return Tooltip(
      message: stale ?? (live ? 'Reading the estate every 10 seconds' : 'The board\'s simulated estate'),
      child: Container(
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(EstateShape.control), border: Border.all(color: stale != null ? LivePalette.brass : LivePalette.border)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [
            _Pulse(color: stale != null ? LivePalette.brass : LivePalette.ink, active: live && stale == null),
            Text(words, style: GoogleFonts.ibmPlexMono(fontSize: 12, letterSpacing: 0.5, color: stale != null ? LivePalette.brassDeep : LivePalette.ink)),
          ],
        ),
      ),
    );
  }
}

/// The live dot: breathes while the estate is answering.
class _Pulse extends StatefulWidget {
  const _Pulse({required this.color, required this.active});
  final Color color;
  final bool active;

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bool reduce = MediaQuery.disableAnimationsOf(context);
    if (widget.active && !reduce) {
      if (!_c.isAnimating) _c.repeat(reverse: true);
    } else {
      _c.stop();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final double v = Easing.standard.transform(_c.value);
        return Transform.scale(
          scale: 0.8 + 0.3 * v,
          child: Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: widget.color.withValues(alpha: 0.35 + 0.65 * v))),
        );
      },
    );
  }
}

class _BadgeButton extends StatelessWidget {
  const _BadgeButton({required this.icon, required this.tooltip, required this.count, required this.selected, required this.onPressed, this.alert = false});
  final IconData icon;
  final String tooltip;
  final int count;
  final bool selected;
  final bool alert;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final Widget button = IconButton(
      tooltip: tooltip,
      isSelected: selected,
      style: IconButton.styleFrom(backgroundColor: selected ? LivePalette.tonal : null),
      onPressed: onPressed,
      icon: Icon(icon, color: LivePalette.ink),
    );
    if (count <= 0) return button;
    return Badge.count(count: count, backgroundColor: alert ? LivePalette.ember : LivePalette.ink, offset: const Offset(-4, 4), child: button);
  }
}

class _Search extends StatefulWidget {
  const _Search({this.autofocus = false, this.onClose});
  final bool autofocus;

  /// The narrow bar's search, opened from its icon: closing folds it back.
  final VoidCallback? onClose;

  @override
  State<_Search> createState() => _SearchState();
}

class _SearchState extends State<_Search> {
  TextEditingController? _controller;

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final TextEditingController controller = _controller ??= TextEditingController(text: state.search);
    return SearchBar(
      controller: controller,
      hintText: 'Find a service, pod or IP',
      elevation: const WidgetStatePropertyAll(0),
      backgroundColor: const WidgetStatePropertyAll(LivePalette.quiet),
      constraints: const BoxConstraints(minHeight: 46, maxHeight: 46),
      textStyle: WidgetStatePropertyAll(GoogleFonts.archivo(fontSize: 15, color: LivePalette.ink)),
      hintStyle: WidgetStatePropertyAll(GoogleFonts.archivo(fontSize: 15, color: LivePalette.muted)),
      leading: const Icon(Icons.search, color: LivePalette.ink),
      autoFocus: widget.autofocus,
      trailing: [
        if (state.search.isNotEmpty || widget.onClose != null)
          IconButton(
            tooltip: widget.onClose == null ? 'Clear' : 'Close the search',
            icon: const Icon(Icons.close, size: 18),
            onPressed: () {
              controller.clear();
              state.setSearch('');
              widget.onClose?.call();
            },
          ),
      ],
      onChanged: state.setSearch,
    );
  }
}

class _NewMenu extends StatelessWidget {
  const _NewMenu({required this.state});
  final ConsoleState state;

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    // On Work, New makes work first: an issue, an epic, a project
    final List<Widget> work = state.view != ConsoleView.work
        ? const []
        : [Padding(padding: const EdgeInsets.fromLTRB(12, 8, 12, 4), child: Text('NEW · ON THE BOARD', style: text.labelSmall)), ...workNewItems(context, state), const Divider()];
    // Live: a change is a pull request to quantlay-infra the ops service writes from a typed form.
    if (state.isLive) {
      return MenuAnchor(
        alignmentOffset: const Offset(0, 8),
        style: const MenuStyle(minimumSize: WidgetStatePropertyAll(Size(300, 0)), maximumSize: WidgetStatePropertyAll(Size(300, double.infinity))),
        menuChildren: [
          ...work,
          Padding(padding: const EdgeInsets.fromLTRB(12, 8, 12, 4), child: Text('NEW · ONE PULL REQUEST, FLUX APPLIES', style: text.labelSmall)),
          MenuItemButton(
            key: const ValueKey('new:deploy'),
            onPressed: () => state.openDeployForm(),
            leadingIcon: const Icon(Icons.rocket_launch_outlined, size: 18),
            child: const Text('Deploy a service…'),
          ),
        ],
        builder: (context, controller, _) => FilledButton.tonalIcon(
          onPressed: () => controller.isOpen ? controller.close() : controller.open(),
          icon: const Icon(Icons.add),
          label: const Text('New'),
        ),
      );
    }
    return MenuAnchor(
      alignmentOffset: const Offset(0, 8),
      style: const MenuStyle(minimumSize: WidgetStatePropertyAll(Size(280, 0)), maximumSize: WidgetStatePropertyAll(Size(280, double.infinity))),
      menuChildren: [
        ...work,
        Padding(padding: const EdgeInsets.fromLTRB(12, 8, 12, 4), child: Text('QUICK CHANGES · A FEW CLICKS', style: text.labelSmall)),
        for (final q in QuickChange.all)
          MenuItemButton(
            onPressed: () => state.openForm(q),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(q.title, style: text.bodyMedium),
                const SizedBox(width: 12),
                Text(q.hint, style: GoogleFonts.ibmPlexMono(fontSize: 9.5, color: LivePalette.muted)),
              ],
            ),
          ),
        const Divider(),
        MenuItemButton(onPressed: state.openComposer, leadingIcon: const Icon(Icons.auto_awesome, size: 18, color: LivePalette.sea), child: const Text('Describe something else')),
      ],
      builder: (context, controller, _) => FilledButton.tonalIcon(
        onPressed: () => controller.isOpen ? controller.close() : controller.open(),
        icon: const Icon(Icons.add),
        label: const Text('New'),
      ),
    );
  }
}
