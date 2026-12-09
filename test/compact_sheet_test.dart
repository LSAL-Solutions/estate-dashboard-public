import 'package:estate_dashboard/console/console_state.dart';
import 'package:estate_dashboard/console/model/estate_data.dart';
import 'package:estate_dashboard/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  setUpAll(noRuntimeFonts);

  testWidgets('a phone: the pane starts closed, Details raises it as a sheet over a scrim, a tap outside closes it, a selection raises it', (tester) async {
    EstateData.current = Estate.fromJson(liveEstateJson());
    tester.view.physicalSize = const Size(412, 880);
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
    final ConsoleState state = tester.widget<ConsoleScope2>(find.byType(ConsoleScope2)).notifier!;

    // Where the pane would be a sheet over the drawing, it starts closed.
    expect(state.paneOpen, isFalse);
    state.go(null);
    await settle(tester);
    state.closeAnalyst();
    await settle(tester, frames: 8);

    // The labelled button brings it up; the drawing is under a scrim.
    expect(find.widgetWithText(FilledButton, 'Details'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Details'));
    await settle(tester, frames: 6);
    expect(state.paneOpen, isTrue);
    expect(find.textContaining('CLUSTER · '), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Details'), findsNothing);

    // A tap on the scrim above the sheet closes it outright.
    await tester.tapAt(const Offset(200, 140));
    await settle(tester, frames: 6);
    expect(state.paneOpen, isFalse);
    expect(find.widgetWithText(FilledButton, 'Details'), findsOneWidget);

    // Choosing a node raises it again, on that node.
    state.select('web');
    await settle(tester, frames: 6);
    expect(state.paneOpen, isTrue);
    expect(state.nodePane, isTrue);
    expect(find.text('quantlay-web'), findsWidgets);

    await unmount(tester);
  });
}
