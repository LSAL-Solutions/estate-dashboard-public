import 'package:estate_dashboard/console/console_state.dart';
import 'package:estate_dashboard/console/model/estate_data.dart';
import 'package:estate_dashboard/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  setUpAll(noRuntimeFonts);

  testWidgets('the frame: the rail of six destinations, the top bar, the brief on load, the panes, the tray', (tester) async {
    await pumpConsole(tester, const EstateApp());
    final ConsoleState state = tester.widget<ConsoleScope2>(find.byType(ConsoleScope2)).notifier!;

    // The rail: seven destinations and the key at its foot.
    expect(find.byType(NavigationRail), findsOneWidget);
    for (final view in ['Estate', 'Work', 'Delivery', 'Platform', 'Agents', 'Models', 'Data']) {
      expect(find.descendant(of: find.byType(NavigationRail), matching: find.text(view)), findsOneWidget);
    }
    expect(find.byTooltip('The key: glyphs, lines and tokens'), findsOneWidget);

    // The top bar at full width: the zoom, the search, the fixtures chip, New, the tray and the
    // brief as badged buttons, the alerts, the sources, Share.
    expect(find.widgetWithText(SegmentedButton<EstateZoom>, 'Cluster'), findsOneWidget);
    expect(find.text('Find a service, pod or IP'), findsOneWidget);
    expect(find.text('FIXTURES'), findsOneWidget);
    expect(find.text('New'), findsOneWidget);
    expect(state.trayLabel, startsWith('CHANGES 3'));
    expect(find.byTooltip(state.trayLabel), findsOneWidget);
    expect(find.byTooltip('Since you left · ${state.needsCount} need you'), findsOneWidget);
    expect(find.text('2 ALERTS'), findsOneWidget);
    expect(find.text('SOURCES 8/9'), findsOneWidget);
    expect(find.text('Share'), findsOneWidget);

    // "Since you left" is open on load, with the board's night.
    expect(find.text('SINCE YOU LEFT · YESTERDAY 18:02 → TODAY 08:05'), findsOneWidget);
    expect(find.text('1 · NEEDS YOU NOW'), findsOneWidget);
    expect(find.text('3 · WHAT CHANGED · BY WHO'), findsOneWidget);
    expect(find.text('▶ Replay the night'), findsOneWidget);
    await tester.tap(find.text('Got it · open the console'));
    await settle(tester);
    expect(find.text('1 · NEEDS YOU NOW'), findsNothing);

    // The Estate view: the floating toolbar keeps the old rail's words in its menus; the traffic
    // filters and Map/List over the map; the cluster's own pane beside it.
    expect(find.byTooltip('Layers'), findsOneWidget);
    expect(find.byTooltip('What-if · replay a scenario'), findsOneWidget);
    // the traffic filters are in Layers, grouped by type, with what the map draws on the
    // services, the fences and the show-only filters
    await tester.tap(find.byTooltip('Layers'));
    await settle(tester);
    for (final caption in ['TRAFFIC · BY KIND', 'ON THE SERVICES', 'NAMESPACES', 'SHOW ONLY']) {
      expect(find.text(caption), findsOneWidget);
    }
    for (final kind in ['Requests', 'Inference', 'Messages', 'Storage', 'Lookups']) {
      expect(find.widgetWithText(CheckboxMenuButton, kind), findsOneWidget);
      expect(find.widgetWithText(FilterChip, kind), findsNothing);
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    expect(find.text('TRAFFIC · BY KIND'), findsNothing);
    expect(find.text('Map'), findsOneWidget);
    expect(find.text('List'), findsOneWidget);
    expect(find.byTooltip('Fit the map (0)'), findsOneWidget);
    expect(find.text('THE BOARD\'S ESTATE · FIXTURES'), findsOneWidget);

    // The pane closes and the map takes the width; the button over the map brings it back.
    await tester.tap(find.byTooltip('Close the pane (the map takes the width)'));
    await settle(tester, frames: 6);
    expect(state.paneOpen, isFalse);
    await tester.tap(find.byTooltip('Show the details pane'));
    await settle(tester, frames: 6);
    expect(state.paneOpen, isTrue);

    // The Changes tray.
    await tester.tap(find.byTooltip(state.trayLabel));
    await settle(tester);
    expect(find.text('CHANGES · EVERY ONE IS A PULL REQUEST'), findsOneWidget);
    expect(find.text('PR #412'), findsOneWidget);
    await tester.tap(find.byTooltip(state.trayLabel));
    await settle(tester);

    // A quick change opens a pull request, into the tray.
    await tester.tap(find.text('New'));
    await settle(tester);
    expect(find.text('QUICK CHANGES · A FEW CLICKS'), findsOneWidget);
    await tester.tap(find.text('Scale a service'));
    await settle(tester);
    expect(find.text('SAME PIPELINE AS THE COMPOSER: CODE, PLAN, POLICY CHECKS, REVIEW, AUDIT'), findsOneWidget);
    await tester.tap(find.text('Open pull request'));
    await settle(tester);
    expect(state.trayLabel, startsWith('CHANGES 4'));
    expect(find.text('Scale api-svc from 3 to 5 replicas'), findsWidgets);

    // Every destination draws in the new frame: its header over the drawing, its pane beside it.
    Future<void> go(String view) async {
      await tester.tap(find.descendant(of: find.byType(NavigationRail), matching: find.text(view)));
      await settle(tester, frames: 6);
    }

    await go('Work');
    expect(state.view, ConsoleView.work);
    expect(find.text('Quantlay Sports'), findsOneWidget);
    expect(find.text('Say it. The board files it.'), findsOneWidget);
    await go('Delivery');
    expect(state.view, ConsoleView.delivery);
    expect(find.text('RUNS'), findsOneWidget);
    // nothing in flight: the page rests on the past deploys instead of looping a replay
    expect(find.text('Nothing is deploying.'), findsOneWidget);
    expect(find.byTooltip('Pause'), findsNothing);
    await go('Platform');
    expect(find.text('Orbits'), findsOneWidget);
    // the board's selection shows its scorecard; with none, the road as a whole
    expect(find.textContaining('SCORECARD'), findsOneWidget);
    state.clearPlatformSelection();
    await settle(tester);
    expect(find.textContaining('workloads ride the paved road.'), findsOneWidget);
    expect(find.textContaining('POLICIES · AS CODE'), findsOneWidget);
    await go('Agents');
    expect(find.text('Crew'), findsOneWidget);
    // the board's agent shows its runs; with none, the crew
    state.selectAgent('');
    await settle(tester);
    expect(find.textContaining('AGENTS · '), findsOneWidget);
    await go('Models');
    expect(find.text('Engines'), findsOneWidget);
    await go('Data');
    expect(find.text('Strata'), findsOneWidget);
    expect(find.text('The lake was not read.'), findsOneWidget);

    // The key opens as a side sheet and closes again.
    await tester.tap(find.byTooltip('The key: glyphs, lines and tokens'));
    await settle(tester, frames: 6);
    expect(find.text('SYMBOLS · BY WHAT THEY DO TO THE FLOW'), findsOneWidget);
    await tester.tap(find.byTooltip('Close the key'));
    await settle(tester, frames: 6);
    expect(find.text('SYMBOLS · BY WHAT THEY DO TO THE FLOW'), findsNothing);

    // Sources and the permalink.
    await tester.tap(find.text('SOURCES 8/9'));
    await settle(tester);
    expect(find.text('READS FROM YOUR TOOLS · WRITES ONLY THROUGH PULL REQUESTS'), findsOneWidget);
    await tester.tap(find.text('Share'));
    await settle(tester);
    expect(find.text('PERMALINK · SCOPE, TIME, LAYERS, LENS, SELECTION'), findsOneWidget);
    expect(find.textContaining('estate://org/?t=T+'), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('the live estate shows what it measures and nothing the board invents', (tester) async {
    EstateData.current = Estate.fromJson(liveEstateJson());
    await pumpConsole(tester, const EstateApp());
    final ConsoleState state = tester.widget<ConsoleScope2>(find.byType(ConsoleScope2)).notifier!;

    // The brief without the board's night; the alerts wait for it.
    expect(find.text('SINCE YOU LEFT'), findsOneWidget);
    expect(find.text('▶ Replay the night'), findsNothing);
    expect(state.analystFor, isNull);
    await tester.tap(find.text('Got it · open the console'));
    await settle(tester);

    // Closing the brief lets the first alert open the analyst, on that node; it reads by itself.
    expect(state.analystFor, 'web');
    expect(find.text('The analyst'), findsOneWidget);
    expect(find.text('READS · RAN BY THEMSELVES'), findsOneWidget);
    state.closeAnalyst();
    await settle(tester, frames: 8);
    expect(find.text('The analyst'), findsNothing);

    // No region, What-if off with its reason, New offers the one live change (deploy a service), Share gone.
    expect(find.text('EASTUS2'), findsNothing);
    expect(find.byTooltip('What-if replays the simulated estate; live readings cannot be rewound.'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'New'));
    await settle(tester);
    expect(find.text('Deploy a service…'), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await settle(tester);
    expect(find.text('Share'), findsNothing);

    // The alert chip counts the service's alerted nodes (web twice, etcd once, the cluster node
    // spark3 once; the degraded cloudflared is not on the list).
    expect(find.text('3 ALERTS'), findsOneWidget);

    // Nothing says SIMULATED; the old map's caption is the service's legend.
    expect(find.textContaining('SIMULATED'), findsNothing);

    // Select the web cell on the map: its pane, then its tabs.
    await tester.tap(find.byKey(const ValueKey('hit:web')));
    await settle(tester);
    expect(state.sel, 'web');
    expect(state.nodePane, isTrue);
    expect(find.text('quantlay-web'), findsWidgets);
    expect(find.textContaining('Read at 2026-10-02 09:15:00 · every 10 s'), findsOneWidget);
    expect(find.text('Traces ↗'), findsNothing);
    expect(find.textContaining('vs yday'), findsNothing);
    await tester.tap(find.text('SLO'));
    await settle(tester);
    expect(find.text('ERROR BUDGET LEFT · 30 DAYS'), findsOneWidget);
    expect(find.textContaining('ERRORS TODAY'), findsNothing);
    await tester.tap(find.text('Reach'));
    await settle(tester);
    expect(find.text('Not available for live data yet'), findsOneWidget);
    await tester.tap(find.text('Access'));
    await settle(tester);
    expect(find.text('No principals read'), findsOneWidget);
    await tester.tap(find.text('Runbook'));
    await settle(tester);
    expect(find.text('Check the rollout and the cells'), findsOneWidget);
    // READ opens the pods table; the restart ACTION pre-fills the block; nothing "runs" a toast.
    expect(find.text('Show pods and events'), findsOneWidget);
    expect(find.text('Dry run'), findsOneWidget);
    expect(find.text('Run'), findsNothing);

    // Back out: the cluster's pane again.
    await tester.tap(find.byTooltip('Back to the cluster'));
    await settle(tester);
    expect(state.nodePane, isFalse);

    // The other destinations: live words, no fixture catalog, no invented buttons.
    Future<void> go(String view) async {
      await tester.tap(find.descendant(of: find.byType(NavigationRail), matching: find.text(view)));
      await settle(tester, frames: 6);
    }

    await go('Models');
    expect(find.text('CATALOG · THE GOLDEN PATH FOR MODELS'), findsNothing);
    expect(find.text('Run suite'), findsNothing);
    expect(find.textContaining('1 model arm'), findsOneWidget);
    await go('Agents');
    expect(find.text('Cap steps'), findsNothing);
    expect(find.text('watcher'), findsWidgets);
    await go('Platform');
    expect(find.textContaining('SIMULATED'), findsNothing);

    await unmount(tester);
  });
}
