import 'package:estate_dashboard/console/console_state.dart';
import 'package:estate_dashboard/console/live/live_map.dart';
import 'package:estate_dashboard/console/model/estate_data.dart';
import 'package:estate_dashboard/console/overlays/editors.dart';
import 'package:estate_dashboard/console/rails/estate_toolbar.dart';
import 'package:estate_dashboard/console/views/estate_live.dart';
import 'package:estate_dashboard/main.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'helpers.dart';

/// The console on a window of the given size, past the intro, the analyst closed.
Future<ConsoleState> openAt(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = 0.62;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(() => EstateData.current = Estate.fixtures);
  await tester.runAsync(() async {
    await tester.pumpWidget(const EstateApp());
    await GoogleFonts.pendingFonts();
  });
  await settle(tester);
  if (find.text('Got it · open the console').evaluate().isNotEmpty) {
    await tester.tap(find.text('Got it · open the console'));
    await settle(tester);
  }
  final ConsoleState state = tester.widget<ConsoleScope2>(find.byType(ConsoleScope2)).notifier!;
  state.closeAnalyst();
  await settle(tester, frames: 8);
  return state;
}

void main() {
  setUpAll(noRuntimeFonts);

  test('the docked editor takes under half the room, never less than its header and a dozen lines, and a short room whole', () {
    expect(EstateLive.logsHeight(900), 405);
    expect(EstateLive.logsHeight(1200), 440);
    expect(EstateLive.logsHeight(500), 260);
    expect(EstateLive.logsHeight(344), 344);
  });

  testWidgets('a phone: the editor docks under the map, which stays in view above it', (tester) async {
    final ConsoleState state = await openAt(tester, const Size(412, 880));
    expect(find.byType(LiveMap), findsOneWidget);
    state.toggleLogs();
    await settle(tester, frames: 6);
    final Rect logs = tester.getRect(find.byType(LogsPanel));
    final Rect map = tester.getRect(find.byType(LiveMap));
    expect(map.bottom, lessThanOrEqualTo(logs.top));
    expect(map.height, greaterThan(200));
    // inside the primary pane, above the bottom bar
    expect(logs.bottom, lessThanOrEqualTo(880 - 92));
    expect(find.byType(EstateToolbar), findsNothing);
  });

  testWidgets('a short window: the editor takes the room under the map bar; Close brings the map and its toolbar back', (tester) async {
    final ConsoleState state = await openAt(tester, const Size(1440, 600));
    expect(find.byType(LiveMap), findsOneWidget);
    expect(find.byType(EstateToolbar), findsOneWidget);
    state.toggleLogs();
    await settle(tester, frames: 6);
    expect(find.byType(LogsPanel), findsOneWidget);
    expect(find.byType(LiveMap), findsNothing);
    expect(find.byType(EstateToolbar), findsNothing);
    state.toggleLogs();
    await settle(tester, frames: 6);
    expect(find.byType(LogsPanel), findsNothing);
    expect(find.byType(LiveMap), findsOneWidget);
    expect(find.byType(EstateToolbar), findsOneWidget);
  });

  testWidgets('live, on a desktop: the node cards\' band is the editor\'s while it is open, and comes back on Close', (tester) async {
    EstateData.current = Estate.fromJson(liveEstateJson());
    final ConsoleState state = await openAt(tester, const Size(1440, 900));
    expect(find.byType(NodeTerrain), findsOneWidget);
    state.toggleLogs();
    await settle(tester, frames: 6);
    expect(find.byType(NodeTerrain), findsNothing);
    final Rect logs = tester.getRect(find.byType(LogsPanel));
    final Rect map = tester.getRect(find.byType(LiveMap));
    expect(map.bottom, lessThanOrEqualTo(logs.top));
    expect(map.height, greaterThan(200));
    expect(logs.height, closeTo(EstateLive.logsHeight(900 - 72 - 24 - 2 - 60), 0.01));
    state.toggleLogs();
    await settle(tester, frames: 6);
    expect(find.byType(LogsPanel), findsNothing);
    expect(find.byType(NodeTerrain), findsOneWidget);
  });
}
