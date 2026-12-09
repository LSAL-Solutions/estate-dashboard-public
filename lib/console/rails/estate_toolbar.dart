import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/scheduler.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../console_state.dart';
import '../live/flow.dart';
import '../live/scene.dart';
import '../maps/map_viewport.dart';
import '../widgets/floating_toolbar.dart';

/// The Estate view's controls, as a Material 3 vertical floating toolbar over the map's right
/// edge, centred down it (clear of the navigation rail on the window's left; owner 2026-10-05):
/// Layers, then the
/// What-if toggle (and, while it is on, the Scenario), then the zoom group. Layers is one M3
/// menu to the toolbar's left, over the map, that holds everything that changes what
/// the map shows, grouped by type (owner 2026-10-03: "consolidate the filters into the layers
/// menu ... group by type"): the traffic by kind (the chips that sat over the map), what is
/// drawn on the services, the namespaces' fences, and the environment and owner the map shows
/// only. Every item changes the live map. Every button has a tooltip; the menus are
/// keyboard-reachable (arrow keys walk the items, Escape returns to the button).
class EstateToolbar extends StatefulWidget {
  const EstateToolbar({super.key, this.cameraHub});

  /// The live map's camera, as the map announces it: given, the zoom group (in, out, fit, the
  /// scale) joins this toolbar, so the map has one set of controls on its right.
  final ValueListenable<MapCamera?>? cameraHub;

  /// Why What-if is off on the live estate (its tooltip there).
  static const String whatIfLiveReason = 'What-if replays the simulated estate; live readings cannot be rewound.';

  /// The gap between the toolbar's edge and a menu that opens beside it.
  static const double menuGap = 8;

  /// The menus' widths: each opens to the toolbar's left, so its right edge (not its left) is
  /// what is placed, and that needs its width before it is laid out. Each is its items' own
  /// width: Layers, a 156 label with a checkbox or a 196 one with a submenu's arrow; the
  /// Scenario, Environment and Owner lists, a 156 label with a radio.
  static const double layersMenuWidth = 244;
  static const double listMenuWidth = 198;

  @override
  State<EstateToolbar> createState() => _EstateToolbarState();
}

class _EstateToolbarState extends State<EstateToolbar> {
  final FocusNode _layers = FocusNode(debugLabel: 'Layers');
  final FocusNode _scenario = FocusNode(debugLabel: 'Scenario');

  @override
  void dispose() {
    _layers.dispose();
    _scenario.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    // what the map is not showing: each kind or layer off, and each "show only" in force
    final int off = FlowKind.filterable.where((k) => state.flowsOff.contains(k.name)).length + MapLayer.all.where((l) => !state.layers.contains(l.id)).length;
    final List<String> only = [if (state.env != 'all') state.envLabel(state.env), if (state.team != 'all') state.teamLabel(state.team)];
    final String tooltip = ['Layers', if (off > 0) '$off off', ...only].join(' · ');
    final int badge = off + only.length;
    // Checks and radio dots in ink, like the rail's: the accent is for alerts.
    final WidgetStateProperty<Color?> inkWhenOn = WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.selected) ? scheme.onSurface : null);
    return Theme(
      data: theme.copyWith(
        checkboxTheme: theme.checkboxTheme.copyWith(fillColor: inkWhenOn, checkColor: WidgetStatePropertyAll(scheme.surface)),
        radioTheme: theme.radioTheme.copyWith(fillColor: inkWhenOn),
      ),
      child: FloatingToolbar(
        semanticLabel: 'Layers and filters',
        children: [
          _Menu(
            focusNode: _layers,
            caption: 'LAYERS',
            width: EstateToolbar.layersMenuWidth,
            items: (first) => [
              const _Section('TRAFFIC · BY KIND', first: true),
              for (final (i, k) in FlowKind.filterable.indexed)
                CheckboxMenuButton(
                  focusNode: i == 0 ? first : null,
                  value: !state.flowsOff.contains(k.name),
                  onChanged: (_) => state.toggleFlow(k.name),
                  closeOnActivate: false,
                  child: _ItemLabel(label: k.label, swatch: k),
                ),
              for (final group in LayerGroup.values) ...[
                _Section(group.caption),
                for (final layer in MapLayer.all.where((l) => l.group == group))
                  CheckboxMenuButton(
                    value: state.layers.contains(layer.id),
                    onChanged: (_) => state.toggleLayer(layer.id),
                    closeOnActivate: false,
                    child: _ItemLabel(label: layer.label, trailing: layer.key),
                  ),
              ],
              // a choice here keeps the menu open, like the checkboxes: the next one is a tap away
              const _Section('SHOW ONLY'),
              _LeftSubmenu(
                menuChildren: [
                  for (final e in state.envOptions)
                    RadioMenuButton<String>(value: e, groupValue: state.env, onChanged: (v) => v == null ? null : state.setEnv(v), closeOnActivate: false, child: _ItemLabel(label: state.envLabel(e))),
                ],
                child: _ItemLabel(label: 'Environment', trailing: state.envLabel(state.env), width: 196),
              ),
              _LeftSubmenu(
                menuChildren: [
                  for (final o in state.teamOptions)
                    RadioMenuButton<String>(value: o, groupValue: state.team, onChanged: (v) => v == null ? null : state.setTeam(v), closeOnActivate: false, child: _ItemLabel(label: state.teamLabel(o))),
                ],
                child: _ItemLabel(label: 'Owner', trailing: state.teamLabel(state.team), width: 196),
              ),
            ],
            button: (open, toggle) => FloatingToolbarButton(
              icon: Icons.layers_outlined,
              selectedIcon: Icons.layers,
              tooltip: tooltip,
              expanded: open,
              badge: badge == 0 ? null : '$badge',
              focusNode: _layers,
              onPressed: toggle,
            ),
          ),
          const FloatingToolbarDivider(),
          FloatingToolbarButton(
            icon: Icons.history,
            tooltip: state.isLive ? EstateToolbar.whatIfLiveReason : state.whatIf ? 'What-if · back to live' : 'What-if · replay a scenario',
            selected: state.whatIf,
            onPressed: state.isLive ? null : () => state.setWhatIf(!state.whatIf),
          ),
          if (state.whatIf)
            _Menu(
              focusNode: _scenario,
              caption: 'SCENARIO',
              width: EstateToolbar.listMenuWidth,
              items: (first) => [
                for (final s in Scenario.values)
                  RadioMenuButton<Scenario>(focusNode: s.index == 0 ? first : null, value: s, groupValue: state.scenario, onChanged: (v) => v == null ? null : state.setScenario(v), child: _ItemLabel(label: s.label)),
              ],
              button: (open, toggle) => FloatingToolbarButton(
                icon: Icons.science_outlined,
                selectedIcon: Icons.science,
                tooltip: 'Scenario · ${state.scenario.label}',
                expanded: open,
                focusNode: _scenario,
                onPressed: toggle,
              ),
            ),
          if (widget.cameraHub != null) ...[
            const FloatingToolbarDivider(),
            FloatingToolbarButton(icon: Icons.add, tooltip: 'Zoom in (+, or Ctrl/Cmd with the wheel)', onPressed: () => widget.cameraHub!.value?.zoomBy(MapViewport.step)),
            FloatingToolbarButton(icon: Icons.remove, tooltip: 'Zoom out (−)', onPressed: () => widget.cameraHub!.value?.zoomBy(1 / MapViewport.step)),
            FloatingToolbarButton(icon: Icons.fit_screen, tooltip: 'Fit the map (0)', onPressed: () => widget.cameraHub!.value?.fitBoard()),
            SizedBox(
              height: 22,
              child: Center(
                child: ValueListenableBuilder<MapCamera?>(
                  valueListenable: widget.cameraHub!,
                  builder: (context, camera, _) => camera == null ? const SizedBox.shrink() : ScaleReadout(key: ObjectKey(camera), camera: camera, style: theme.textTheme.labelSmall!.copyWith(letterSpacing: 0.4, color: scheme.onSurfaceVariant)),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A toolbar button that opens an M3 menu to the toolbar's left (over the map), top-aligned
/// with the button, under a runner caption. Opened from the keyboard (the button has focus), the
/// menu takes focus on its first item, as the menu-button pattern has it; Escape gives it back
/// to the button.
class _Menu extends StatefulWidget {
  const _Menu({required this.focusNode, required this.caption, required this.width, required this.items, required this.button});
  final FocusNode focusNode;
  final String caption;

  /// The menu's width: its right edge sits [EstateToolbar.menuGap] left of the toolbar.
  final double width;

  /// The items; the first one takes `first` as its focus node.
  final List<Widget> Function(FocusNode first) items;
  final Widget Function(bool open, VoidCallback toggle) button;

  @override
  State<_Menu> createState() => _MenuState();
}

class _MenuState extends State<_Menu> {
  final FocusNode _first = FocusNode(debugLabel: 'First menu item');

  @override
  void dispose() {
    _first.dispose();
    super.dispose();
  }

  void _onOpen() {
    if (!widget.focusNode.hasFocus) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _first.context != null) _first.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    return MenuAnchor(
      childFocusNode: widget.focusNode,
      onOpen: _onOpen,
      // From the button's top-left corner, back past the toolbar's 8 dp padding, a gap and the
      // menu's own width (its items' and the menu's padding either side).
      style: MenuStyle(alignment: AlignmentDirectional.topStart, fixedSize: WidgetStatePropertyAll(Size.fromWidth(widget.width))),
      alignmentOffset: Offset(-(menuOuterWidth(context, widget.width) + FloatingToolbar.containerPadding + EstateToolbar.menuGap), -FloatingToolbar.containerPadding),
      menuChildren: [
        Semantics(
          header: true,
          child: Padding(padding: const EdgeInsets.fromLTRB(8, 6, 8, 4), child: Text(widget.caption, style: text.labelSmall)),
        ),
        ...widget.items(_first),
      ],
      builder: (context, controller, _) => widget.button(controller.isOpen, () => controller.isOpen ? controller.close() : controller.open()),
    );
  }
}

/// A menu's width on the screen: its items' [width] and the theme's menu padding either side.
double menuOuterWidth(BuildContext context, double width) {
  final EdgeInsetsGeometry? padding = MenuTheme.of(context).style?.padding?.resolve(const {});
  return width + (padding?.horizontal ?? 0);
}

/// A submenu of the Layers menu that opens to its left, as the menu opens to the toolbar's: on
/// the map, not over the toolbar or the pane beside it. Its arrow points the way it opens.
class _LeftSubmenu extends StatelessWidget {
  const _LeftSubmenu({required this.menuChildren, required this.child});
  final List<Widget> menuChildren;
  final Widget child;

  /// Between the Layers menu's left edge and the submenu's right.
  static const double gap = 4;

  @override
  Widget build(BuildContext context) {
    // the row sits inside the Layers menu's padding: back past it, the gap and the submenu
    final double inset = MenuTheme.of(context).style?.padding?.resolve(const {})?.resolve(Directionality.of(context)).left ?? 0;
    return SubmenuButton(
      menuStyle: const MenuStyle(alignment: AlignmentDirectional.topStart, fixedSize: WidgetStatePropertyAll(Size.fromWidth(EstateToolbar.listMenuWidth))),
      alignmentOffset: Offset(-(menuOuterWidth(context, EstateToolbar.listMenuWidth) + inset + gap), 0),
      submenuIcon: const WidgetStatePropertyAll(Icon(Icons.arrow_left)),
      menuChildren: menuChildren,
      child: child,
    );
  }
}

/// A group's caption inside a menu: a rule above it (none above the first), the words in the
/// runner style. A header for screen readers; never focused, so the arrows skip it.
class _Section extends StatelessWidget {
  const _Section(this.caption, {this.first = false});
  final String caption;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Semantics(
      header: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!first) const Divider(height: 9, thickness: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 2),
            child: Text(caption, style: theme.textTheme.labelSmall!.copyWith(fontSize: 9.5, letterSpacing: 1.1, color: theme.colorScheme.onSurfaceVariant)),
          ),
        ],
      ),
    );
  }
}

/// A menu item's words: the label in Archivo, and a key word or the current value at the right
/// in IBM Plex Mono ("dots ×n", "rings", "All teams"), or a traffic kind's own line.
class _ItemLabel extends StatelessWidget {
  const _ItemLabel({required this.label, this.trailing, this.swatch, this.width = 156});
  final String label;
  final String? trailing;
  final FlowKind? swatch;
  final double width;

  @override
  Widget build(BuildContext context) {
    final TextStyle body = Theme.of(context).textTheme.bodyMedium!;
    return SizedBox(
      width: width,
      child: Row(
        children: [
          Expanded(child: Text(label, style: body, maxLines: 1, overflow: TextOverflow.ellipsis)),
          if (trailing != null) ...[
            const SizedBox(width: 12),
            Text(trailing!, style: GoogleFonts.ibmPlexMono(fontSize: 10, color: const Color(0xFF8A857C))),
          ],
          if (swatch != null) ...[
            const SizedBox(width: 12),
            CustomPaint(size: const Size(26, 10), painter: FlowSwatch(swatch!)),
          ],
        ],
      ),
    );
  }
}

/// The camera's scale as a percentage. The viewport fits the board during layout, so a change
/// can arrive mid-frame; the readout then waits for the frame to finish before it rebuilds.
class ScaleReadout extends StatefulWidget {
  const ScaleReadout({super.key, required this.camera, required this.style});
  final MapCamera camera;
  final TextStyle style;

  @override
  State<ScaleReadout> createState() => _ScaleReadoutState();
}

class _ScaleReadoutState extends State<ScaleReadout> {
  bool _queued = false;

  @override
  void initState() {
    super.initState();
    widget.camera.addListener(_changed);
  }

  @override
  void didUpdateWidget(ScaleReadout old) {
    super.didUpdateWidget(old);
    if (old.camera != widget.camera) {
      old.camera.removeListener(_changed);
      widget.camera.addListener(_changed);
    }
  }

  @override
  void dispose() {
    widget.camera.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    final SchedulerPhase phase = SchedulerBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.idle || phase == SchedulerPhase.postFrameCallbacks) {
      if (mounted) setState(() {});
      return;
    }
    if (_queued) return;
    _queued = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _queued = false;
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) => Text('${(widget.camera.scale * 100).round()}%', style: widget.style);
}
