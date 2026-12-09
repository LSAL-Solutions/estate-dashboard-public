import 'package:estate_dashboard/console/console_state.dart';
import 'package:estate_dashboard/console/model/estate_data.dart';
import 'package:estate_dashboard/console/model/work.dart';
import 'package:estate_dashboard/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

ConsoleState stateOf(WidgetTester tester) => tester.widget<ConsoleScope2>(find.byType(ConsoleScope2)).notifier!;

/// The board chat's text field, found by its placeholder.
Finder boardField() => find.ancestor(of: find.text('add issue “…” to QL-E1 p1'), matching: find.byType(TextField));

void main() {
  setUpAll(noRuntimeFonts);

  testWidgets('Work: the portfolio prints the day, its epics open into lanes, the team filter narrows it, a project opens as a board', (tester) async {
    await pumpConsole(tester, const EstateApp());
    final ConsoleState state = stateOf(tester);
    state.go('work');
    await settle(tester, frames: 6);

    expect(state.view, ConsoleView.work);
    expect(find.text('SAMPLE'), findsOneWidget);
    expect(find.text('2 running'), findsOneWidget);
    expect(find.text('2 wait on you'), findsOneWidget);
    expect(find.text('\$1.54 today'), findsOneWidget);
    expect(find.text('Quantlay Sports'), findsOneWidget);
    expect(find.text('11 open · 18 done'), findsOneWidget);
    expect(find.text('1 asks you'), findsOneWidget); // QL-E3 waits on #49

    // QL-E1 and ES-E2 start open; a tap on the row closes it
    expect(find.text('Open QL-E1 →'), findsOneWidget);
    expect(state.workExpanded, {'QL-E1', 'ES-E2'}); // Estate's card sits below the fold
    await tester.tap(find.text('Live mode — match the real game against saved paths'));
    await settle(tester);
    expect(find.text('Open QL-E1 →'), findsNothing);

    // Platform's epics live in StateBlock and Estate only
    await tester.tap(find.widgetWithText(InkWell, 'Platform').first);
    await settle(tester);
    expect(state.workTeam, 'platform');
    expect(find.text('Live résumé'), findsNothing);
    expect(find.text('StateBlock'), findsOneWidget);
    await tester.tap(find.widgetWithText(InkWell, 'All teams'));
    await settle(tester);

    // a project as a board: four columns, backlog and done counted beside them
    await tester.tap(find.byTooltip('Open Quantlay Sports as a board'));
    await settle(tester, frames: 6);
    expect(state.workTab, WorkTab.board);
    for (final column in ['INBOX', 'TODO', 'IN PROGRESS', 'REVIEW']) {
      expect(find.text(column), findsOneWidget, reason: column);
    }
    expect(find.text('backlog 3 · done 18'), findsOneWidget);
    expect(find.byKey(const ValueKey('work-card-64')), findsOneWidget);
    expect(find.byKey(const ValueKey('work-card-52')), findsNothing); // StateBlock's
    await unmount(tester);
  });

  testWidgets('Work’s board: a question answered on its card runs, an arrival files, the chat adds and moves', (tester) async {
    await pumpConsole(tester, const EstateApp());
    final ConsoleState state = stateOf(tester);
    state.go('work:board:QL');
    await settle(tester, frames: 6);
    expect(state.workTab, WorkTab.board);

    // #49 asks which game leads on a phone: an answer sets the builder running and says so
    await tester.tap(find.descendant(of: find.byKey(const ValueKey('work-card-49')), matching: find.text('Next kickoff')));
    await settle(tester);
    expect(state.work.issue(49)!.running, isTrue);
    expect(find.text('#49: Next kickoff'), findsOneWidget);
    expect(find.text('builder picks it up with “Next kickoff”. I’ll ping you when #49 reaches review.'), findsOneWidget);
    expect(find.text('1 waits on you'), findsOneWidget);

    // #64 files where triage suggests, as a fix in todo
    await tester.tap(find.descendant(of: find.byKey(const ValueKey('work-card-64')), matching: find.text('File it')));
    await settle(tester);
    expect(state.work.issue(64)!.status, WorkStatus.todo);
    expect(find.text('Filed #64 under QL-E1.'), findsOneWidget);

    // the chat files an issue
    await tester.enterText(boardField(), 'add bug “Retry on 429” to QL-E1 p1');
    await tester.tap(find.byTooltip('Send'));
    await settle(tester);
    expect(state.work.issue(67)?.title, 'Retry on 429');
    expect(find.text('Filed #67. It sits in Todo until you or the builder pick it up.'), findsOneWidget);
    expect(find.byKey(const ValueKey('work-card-67')), findsOneWidget);

    // a suggestion fills the draft (it never sends); Enter sends it
    await tester.tap(find.text('move #48 to done'));
    await settle(tester);
    expect(state.work.issue(48)!.status, WorkStatus.review);
    expect(tester.widget<TextField>(boardField()).controller!.text, 'move #48 to done');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await settle(tester);
    expect(state.work.issue(48)!.status, WorkStatus.done);
    expect(find.byKey(const ValueKey('work-card-48')), findsNothing, reason: 'the board draws no done column');
    expect(find.text('Moved #48 to done.'), findsOneWidget);

    // and the page follows the chat: an epic as a board
    await tester.enterText(boardField(), 'show SB-E1');
    await tester.tap(find.byTooltip('Send'));
    await settle(tester);
    expect((state.workProject, state.workEpic), ('SB', 'SB-E1'));
    expect(find.byKey(const ValueKey('work-card-52')), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('a phone: Work stands on the bar beside Estate, Delivery and Agents; Platform, Models and Data wait under More', (tester) async {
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
    final ConsoleState state = stateOf(tester);
    state.go(null);
    await settle(tester);

    final Finder bar = find.byType(NavigationBar);
    for (final label in ['Estate', 'Work', 'Delivery', 'Agents', 'More']) {
      expect(find.descendant(of: bar, matching: find.text(label)), findsOneWidget, reason: label);
    }
    expect(find.descendant(of: bar, matching: find.text('Platform')), findsNothing);

    await tester.tap(find.descendant(of: bar, matching: find.text('Work')));
    await settle(tester, frames: 6);
    expect(state.view, ConsoleView.work);

    await tester.tap(find.descendant(of: bar, matching: find.text('More')));
    await settle(tester, frames: 6);
    for (final label in ['Platform', 'Models', 'Data']) {
      expect(find.widgetWithText(ListTile, label), findsOneWidget, reason: label);
    }
    await tester.tap(find.widgetWithText(ListTile, 'Data'));
    await settle(tester, frames: 6);
    expect(state.view, ConsoleView.data);
    expect(tester.widget<NavigationBar>(bar).selectedIndex, 4);
    await unmount(tester);
  });
}
