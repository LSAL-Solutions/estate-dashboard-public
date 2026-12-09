import 'package:estate_dashboard/console/console_state.dart';
import 'package:estate_dashboard/console/frame/live_frame.dart';
import 'package:estate_dashboard/console/live/live_map.dart';
import 'package:estate_dashboard/console/live/scene.dart';
import 'package:estate_dashboard/console/maps/map_viewport.dart';
import 'package:estate_dashboard/console/model/estate_data.dart';
import 'package:estate_dashboard/console/overlays/editors.dart';
import 'package:estate_dashboard/console/overlays/table_view.dart';
import 'package:estate_dashboard/console/rails/estate_toolbar.dart';
import 'package:estate_dashboard/console/widgets/floating_toolbar.dart';
import 'package:estate_dashboard/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'deploys_test.dart' show withRun;
import 'helpers.dart';

ConsoleState stateOf(WidgetTester tester) => tester.widget<ConsoleScope2>(find.byType(ConsoleScope2)).notifier!;

/// The Estate toolbar's own badges (the zoom group has none).
Finder toolbarBadges() => find.descendant(of: find.byType(EstateToolbar), matching: find.byType(Badge));

FloatingToolbarButton buttonFor(WidgetTester tester, String tooltip) => tester.widget<FloatingToolbarButton>(find.ancestor(of: find.byTooltip(tooltip), matching: find.byType(FloatingToolbarButton)));

Future<ConsoleState> openConsole(WidgetTester tester) async {
  await pumpConsole(tester, const EstateApp());
  await tester.tap(find.text('Got it · open the console'));
  await settle(tester);
  return stateOf(tester);
}

void main() {
  setUpAll(noRuntimeFonts);

  testWidgets('one toolbar floats over the map\'s right edge, clear of the navigation rail, with the zoom group; the map keeps clear of it; closing the pane re-lays the map wider and larger', (tester) async {
    final ConsoleState state = await openConsole(tester);

    expect(find.byType(EstateToolbar), findsOneWidget);
    expect(find.bySemanticsLabel('Layers and filters'), findsOneWidget);
    // Over the primary pane, 16 in from its right and centred down the map, under the bar with
    // Map / List; nowhere near the navigation rail on the window's left.
    final Rect slot = tester.getRect(find.byType(MapViewport));
    final Rect bar = tester.getRect(find.byType(EstateToolbar));
    // (the pane's 1 px border sits between)
    expect(slot.right - bar.right, closeTo(16, 1.5));
    expect(bar.left, greaterThan(LiveFrame.railWidth + slot.width / 2));
    expect(bar.center.dy, closeTo(slot.center.dy, 1.5));
    expect(bar.width, FloatingToolbar.containerExtent);
    expect(bar.top, greaterThan(slot.top - 1));
    // Every button has a tooltip; What-if sits after one divider, the zoom group after another.
    for (final tip in ['Layers', 'What-if · replay a scenario', 'Zoom in (+, or Ctrl/Cmd with the wheel)', 'Zoom out (−)', 'Fit the map (0)']) {
      expect(find.byTooltip(tip), findsOneWidget);
    }
    // Lens and Filters are gone: the filters are in Layers, and the lens had no contours to drive.
    expect(find.byTooltip('Filters'), findsNothing);
    expect(find.byTooltip('Lens · Latency'), findsNothing);
    // and the traffic chips no longer sit over the map
    for (final kind in ['Requests', 'Inference', 'Messages', 'Storage', 'Lookups']) {
      expect(find.widgetWithText(FilterChip, kind), findsNothing);
    }
    expect(find.descendant(of: find.byType(EstateToolbar), matching: find.byType(FloatingToolbarDivider)), findsNWidgets(2));

    // The map's fit leaves the toolbar clear (the board can still be panned under it).
    Matrix4 camera() => tester.widget<InteractiveViewer>(find.byType(InteractiveViewer)).transformationController!.value;
    final double boardRight = slot.left + camera().storage[12] + tester.widget<LiveMap>(find.byType(LiveMap)).scene.size.width * camera().getMaxScaleOnAxis();
    expect(boardRight, lessThanOrEqualTo(bar.left));
    int readout() => int.parse(tester.widget<Text>(find.descendant(of: find.byType(EstateToolbar), matching: find.textContaining('%'))).data!.replaceAll('%', ''));
    final int open = readout();
    expect((camera().getMaxScaleOnAxis() * 100).round(), open);

    // In a wide, short window the pane closing lets the map lay itself out for the whole width
    // (a wider board, the wells in a column) and draw larger; the pane opens again and it is
    // the size it was.
    tester.view.physicalSize = const Size(1600, 700);
    await settle(tester, frames: 6);
    final int before = readout();
    expect(tester.widget<LiveMap>(find.byType(LiveMap)).scene.size.width, 1000);
    state.togglePane();
    await settle(tester, frames: 10);
    expect(tester.widget<LiveMap>(find.byType(LiveMap)).scene.size.width, greaterThan(1000));
    expect(readout(), greaterThan(before));
    state.togglePane();
    await settle(tester, frames: 10);
    expect(tester.widget<LiveMap>(find.byType(LiveMap)).scene.size.width, 1000);
    expect(readout(), before);
    tester.view.physicalSize = const Size(1440, 900);
    await settle(tester, frames: 6);

    // List: the table starts clear of the toolbar, which stays.
    state.setShowAs(ShowAs.list);
    await settle(tester);
    expect(find.byType(EstateToolbar), findsOneWidget);
    expect(tester.getRect(find.byType(TableView)).right, lessThanOrEqualTo(tester.getRect(find.byType(EstateToolbar)).left));
    state.setShowAs(ShowAs.map);
    await settle(tester);

    // The Logs editor docks under the map inside the primary pane: the map stays in view above
    // it, smaller, with the toolbar still in the map's room; the node cards' band is the editor's.
    state.toggleLogs();
    await settle(tester);
    final Rect logs = tester.getRect(find.byType(LogsPanel));
    final Rect map = tester.getRect(find.byType(LiveMap));
    expect(logs.left, closeTo(LiveFrame.railWidth, 2));
    expect(map.bottom, lessThanOrEqualTo(logs.top));
    expect(map.height, greaterThan(200));
    expect(tester.getRect(find.byType(EstateToolbar)).bottom, lessThanOrEqualTo(logs.top));
    state.toggleLogs();
    await settle(tester);
    expect(find.byType(LogsPanel), findsNothing);
    state.pickView(ConsoleView.platform);
    state.clearPlatformSelection();
    await settle(tester);
    expect(find.byType(EstateToolbar), findsNothing);
    expect(find.textContaining('POLICIES · AS CODE'), findsOneWidget);
    state.openPolicy(EstateData.policies.first);
    await settle(tester);
    expect(tester.getRect(find.byType(PolicyEditor)).left, LiveFrame.railWidth);

    await unmount(tester);
  });

  testWidgets('Layers: one menu beside the toolbar, grouped by type (traffic by kind, on the services, namespaces, show only); every item calls through; the badge counts what the map is not showing', (tester) async {
    final ConsoleState state = await openConsole(tester);

    // Everything on, nothing filtered: no badge. The button is one node: a button, its tooltip
    // as the label, collapsed.
    expect(tester.getSemantics(find.byTooltip('Layers')), isSemantics(tooltip: 'Layers', isButton: true, hasExpandedState: true, isExpanded: false, hasTapAction: true));
    expect(toolbarBadges(), findsNothing);
    expect(buttonFor(tester, 'Layers').expanded, isFalse);

    await tester.tap(find.byTooltip('Layers'));
    await settle(tester);
    expect(find.text('LAYERS'), findsOneWidget);
    // the groups, in this order, each a header
    final List<String> groups = ['TRAFFIC · BY KIND', 'ON THE SERVICES', 'NAMESPACES', 'SHOW ONLY'];
    for (var i = 0; i < groups.length; i++) {
      expect(find.text(groups[i]), findsOneWidget);
      if (i > 0) expect(tester.getRect(find.text(groups[i])).top, greaterThan(tester.getRect(find.text(groups[i - 1])).top));
    }
    expect(tester.getSemantics(find.text('ON THE SERVICES')), isSemantics(label: 'ON THE SERVICES', isHeader: true));
    // the five traffic kinds (the chips that sat over the map), each with its line; then the layers
    expect(find.byType(CheckboxMenuButton), findsNWidgets(FlowKind.filterable.length + MapLayer.all.length));
    for (final kind in FlowKind.filterable) {
      final Finder item = find.widgetWithText(CheckboxMenuButton, kind.label);
      expect(tester.widget<CheckboxMenuButton>(item).value, isTrue);
      expect(tester.getRect(item).top, greaterThan(tester.getRect(find.text('TRAFFIC · BY KIND')).top));
      expect(tester.getRect(item).top, lessThan(tester.getRect(find.text('ON THE SERVICES')).top));
    }
    expect(MapLayer.all.map((l) => l.id), ['pods', 'memory', 'readings', 'deploys', 'fences']);
    for (final layer in MapLayer.all) {
      expect(find.widgetWithText(CheckboxMenuButton, layer.label), findsOneWidget);
      expect(find.widgetWithText(CheckboxMenuButton, layer.key), findsOneWidget);
      expect(tester.widget<CheckboxMenuButton>(find.widgetWithText(CheckboxMenuButton, layer.label)).value, isTrue);
    }
    expect(tester.getRect(find.widgetWithText(CheckboxMenuButton, 'Fences')).top, greaterThan(tester.getRect(find.text('NAMESPACES')).top));
    // The open menu's trigger draws the selected style; the menu opens to the toolbar's left,
    // over the map, its right edge a gap from the toolbar.
    expect(buttonFor(tester, 'Layers').expanded, isTrue);
    final Rect bar = tester.getRect(find.byType(EstateToolbar));
    final Rect panel = tester.getRect(find.ancestor(of: find.text('LAYERS'), matching: find.byType(Material)).first);
    expect(tester.getRect(find.widgetWithText(SubmenuButton, 'Owner')).width, EstateToolbar.layersMenuWidth);
    expect(panel.right, closeTo(bar.left - EstateToolbar.menuGap, 1.5));
    // top-aligned with the toolbar where the window has room under it, else lifted just enough
    // to stay in the window
    expect(panel.top, lessThanOrEqualTo(bar.top + 1.5));
    expect(panel.bottom, lessThanOrEqualTo(tester.view.physicalSize.height / tester.view.devicePixelRatio));

    // Requests and Pods off: two; the menu stays open for the next one.
    await tester.tap(find.widgetWithText(CheckboxMenuButton, 'Requests'));
    await tester.tap(find.widgetWithText(CheckboxMenuButton, 'Pods'));
    await settle(tester);
    expect(state.flowsOff, {'request'});
    expect(state.layers.contains('pods'), isFalse);
    expect(find.descendant(of: toolbarBadges(), matching: find.text('2')), findsOneWidget);
    expect(find.byTooltip('Layers · 2 off'), findsOneWidget);
    expect(find.text('LAYERS'), findsOneWidget);

    // Show only: the environment and the owner, submenus of radio items with the current value.
    expect(find.byType(SubmenuButton), findsNWidgets(2));
    await tester.tap(find.widgetWithText(SubmenuButton, 'Environment'));
    await settle(tester);
    for (final e in state.envOptions) {
      expect(find.widgetWithText(RadioMenuButton<String>, state.envLabel(e)), findsOneWidget);
    }
    // the submenu opens to the Layers menu's left too, on the map
    final Rect prod = tester.getRect(find.widgetWithText(RadioMenuButton<String>, 'Prod'));
    final Rect sub = tester.getRect(find.ancestor(of: find.widgetWithText(RadioMenuButton<String>, 'Prod'), matching: find.byType(Material)).first);
    expect(prod.width, EstateToolbar.listMenuWidth);
    expect(sub.right, lessThan(tester.getRect(find.ancestor(of: find.text('LAYERS'), matching: find.byType(Material)).first).left));
    await tester.tap(find.widgetWithText(RadioMenuButton<String>, 'Prod'));
    await settle(tester);
    expect(state.env, 'prod');
    expect(find.byTooltip('Layers · 2 off · Prod'), findsOneWidget);
    expect(find.descendant(of: toolbarBadges(), matching: find.text('3')), findsOneWidget);
    // the menu stays open: the owner is the next tap
    expect(find.text('LAYERS'), findsOneWidget);
    await tester.tap(find.widgetWithText(SubmenuButton, 'Owner'));
    await settle(tester);
    for (final o in state.teamOptions) {
      expect(find.widgetWithText(RadioMenuButton<String>, state.teamLabel(o)), findsOneWidget);
    }
    await tester.tap(find.widgetWithText(RadioMenuButton<String>, 'Web'));
    await settle(tester);
    expect(state.team, 'web');
    expect(find.byTooltip('Layers · 2 off · Prod · Web'), findsOneWidget);

    // Back to everything: no badge.
    state.toggleFlow('request');
    state.toggleLayer('pods');
    state.setEnv('all');
    state.setTeam('all');
    await settle(tester);
    expect(toolbarBadges(), findsNothing);
    expect(find.byTooltip('Layers'), findsOneWidget);

    // Escape closes the menu.
    await tester.tap(find.byTooltip('Layers'));
    await settle(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    expect(find.text('LAYERS'), findsNothing);

    await unmount(tester);
  });

  testWidgets('every item in Layers changes what the live map paints: each traffic kind, pods, memory, readings, a deploy\'s halo, the fences, and show only', (tester) async {
    // a deploy in flight, so its halo is on the map; animations off, so two paints are alike
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    EstateData.current = Estate.fromJson(withRun());
    await pumpConsole(tester, const EstateApp());
    final ConsoleState state = stateOf(tester);
    state.go(null);
    state.closeAnalyst();
    state.applyLive(Estate.fromJson(withRun()));
    await settle(tester);
    expect(state.activeDeploys, isNotEmpty);

    // The map's own two painters (the ground and the moving layer), painted into a canvas that
    // counts what it is asked to draw.
    int painted() {
      final _CountingCanvas canvas = _CountingCanvas();
      final Iterable<CustomPainter> painters = tester
          .widgetList<CustomPaint>(find.descendant(of: find.byType(LiveMap), matching: find.byType(CustomPaint)))
          .map((w) => w.painter)
          .whereType<CustomPainter>()
          .where((p) => p.runtimeType.toString().contains('Ground') || p.runtimeType.toString().contains('Motion'));
      expect(painters, hasLength(2));
      for (final p in painters) {
        p.paint(canvas, tester.widget<LiveMap>(find.byType(LiveMap)).scene.size);
      }
      return canvas.calls;
    }

    final int all = painted();
    final Scene scene = tester.widget<LiveMap>(find.byType(LiveMap)).scene;
    for (final kind in FlowKind.filterable.where((k) => scene.flows.any((f) => f.kind == k))) {
      state.toggleFlow(kind.name);
      await settle(tester);
      expect(painted(), lessThan(all), reason: '${kind.label} off draws less');
      state.toggleFlow(kind.name);
      await settle(tester);
      expect(painted(), all, reason: '${kind.label} back on draws it again');
    }
    expect(scene.flows.any((f) => f.kind == FlowKind.request), isTrue);
    for (final layer in MapLayer.all) {
      state.toggleLayer(layer.id);
      await settle(tester);
      expect(painted(), lessThan(all), reason: '${layer.label} off draws less');
      state.toggleLayer(layer.id);
      await settle(tester);
      expect(painted(), all, reason: '${layer.label} back on draws it again');
    }
    // show only: what is not in the environment is drawn dimmed (a layer of its own each)
    state.setEnv(state.envOptions.firstWhere((e) => e != 'all'));
    await settle(tester);
    expect(painted(), greaterThan(all));
    state.setEnv('all');
    await settle(tester);
    expect(painted(), all);

    await unmount(tester);
  });

  testWidgets('What-if: a toggle in the selected style, with the Scenario menu while it is on; disabled live with its reason', (tester) async {
    final ConsoleState state = await openConsole(tester);

    expect(buttonFor(tester, 'What-if · replay a scenario').selected, isFalse);
    expect(find.byTooltip('Scenario · ${state.scenario.label}'), findsNothing);
    await tester.tap(find.byTooltip('What-if · replay a scenario'));
    await settle(tester);
    expect(state.whatIf, isTrue);
    expect(buttonFor(tester, 'What-if · back to live').selected, isTrue);

    await tester.tap(find.byTooltip('Scenario · Database slows'));
    await settle(tester);
    expect(find.text('SCENARIO'), findsOneWidget);
    await tester.tap(find.widgetWithText(RadioMenuButton<Scenario>, 'Branch link down'));
    await settle(tester);
    expect(state.scenario, Scenario.branch);
    expect(find.byTooltip('Scenario · Branch link down'), findsOneWidget);

    await tester.tap(find.byTooltip('What-if · back to live'));
    await settle(tester);
    expect(state.whatIf, isFalse);
    expect(find.byTooltip('Scenario · Branch link down'), findsNothing);
    await unmount(tester);

    // Live: disabled, the reason as its tooltip.
    EstateData.current = Estate.fromJson(liveEstateJson());
    final ConsoleState live = await openConsole(tester);
    final IconButton whatIf = tester.widget<IconButton>(find.descendant(of: find.byTooltip(EstateToolbar.whatIfLiveReason), matching: find.byType(IconButton)));
    expect(whatIf.onPressed, isNull);
    expect(EstateToolbar.whatIfLiveReason, 'What-if replays the simulated estate; live readings cannot be rewound.');
    await tester.tap(find.byTooltip(EstateToolbar.whatIfLiveReason), warnIfMissed: false);
    await settle(tester);
    expect(live.whatIf, isFalse);
    // The live filters (in Layers) list the estate's own values.
    await tester.tap(find.byTooltip('Layers'));
    await settle(tester);
    await tester.tap(find.widgetWithText(SubmenuButton, 'Owner'));
    await settle(tester);
    for (final o in live.teamOptions) {
      expect(find.widgetWithText(RadioMenuButton<String>, live.teamLabel(o)), findsOneWidget);
    }
    await unmount(tester);
  });

  testWidgets('the menus are keyboard-reachable: focus the button, Enter opens on the first item, arrows walk, Space toggles, Escape returns', (tester) async {
    final ConsoleState state = await openConsole(tester);
    final FocusNode node = buttonFor(tester, 'Layers').focusNode!;
    node.requestFocus();
    await settle(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await settle(tester);
    expect(find.text('LAYERS'), findsOneWidget);
    // Focus is on the first item (Requests; the group's caption is not focusable): Space toggles
    // it off; Down walks to Inference.
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await settle(tester);
    expect(state.flowsOff, {'request'});
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await settle(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await settle(tester);
    expect(state.flowsOff, {'request', 'inference'});
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    expect(find.text('LAYERS'), findsNothing);
    expect(node.hasFocus, isTrue);
    await unmount(tester);
  });
}

/// A canvas that counts what it is asked to draw (every call, whatever it is).
class _CountingCanvas implements Canvas {
  int calls = 0;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    calls++;
    return null;
  }
}
