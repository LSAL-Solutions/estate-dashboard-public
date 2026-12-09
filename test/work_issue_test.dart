import 'dart:convert';

import 'package:estate_dashboard/console/console_state.dart';
import 'package:estate_dashboard/console/model/estate_data.dart';
import 'package:estate_dashboard/console/model/live_estate.dart';
import 'package:estate_dashboard/console/model/work.dart';
import 'package:estate_dashboard/console/model/work_commands.dart';
import 'package:estate_dashboard/console/model/work_fixtures.dart';
import 'package:estate_dashboard/console/work/board_chat.dart';
import 'package:estate_dashboard/console/work/overview.dart';
import 'package:estate_dashboard/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

ConsoleState stateOf(WidgetTester tester) => tester.widget<ConsoleScope2>(find.byType(ConsoleScope2)).notifier!;

/// A text field by its hint.
Finder fieldHinted(String hint) => find.byWidgetPredicate((w) => w is TextField && w.decoration?.hintText == hint);

void main() {
  setUpAll(noRuntimeFonts);
  const WorkBoard board = WorkFixtures.board;
  const String at = '2026-10-06T14:02:00.000Z';

  group('the issue model', () {
    test('a link reads its kind and a name from its address', () {
      expect(WorkLinkKind.of('https://claude.ai/artifact/DPNMK51PUuCWoeo8YUCucA'), WorkLinkKind.canvas);
      expect(WorkLinkKind.of('https://www.figma.com/design/abc/Board'), WorkLinkKind.canvas);
      expect(WorkLinkKind.of('https://github.com/lcoleman0422/estate-dashboard/pull/9'), WorkLinkKind.pr);
      expect(WorkLinkKind.of('https://github.com/lcoleman0422/estate-dashboard/actions/runs/123'), WorkLinkKind.run);
      expect(WorkLinkKind.of('https://docs.google.com/document/d/x'), WorkLinkKind.doc);
      expect(WorkLinkKind.of('https://example.com/notes'), WorkLinkKind.link);
      expect(const WorkLink('https://github.com/lcoleman0422/estate-dashboard/pull/9').title, 'estate-dashboard#9');
      expect(const WorkLink('https://claude.ai/artifact/DPNMK51PUuCWoeo8YUCucA').title, 'artifact DPNMK51P');
      expect(const WorkLink('https://claude.ai/artifact/x', label: 'Estate Console Redesign').title, 'Estate Console Redesign');
    });

    test('a comment, a link, an edit, a pause and a take-over each land on the issue and in its thread', () {
      WorkOutcome o = board.apply(const CommentIssue(41, 'also cover the overtime case'), at: at);
      WorkIssue i = o.board.issue(41)!;
      expect((i.thread.last.who, i.thread.last.text, i.thread.last.at), ('you', 'also cover the overtime case', at));
      expect(i.thread, hasLength(5));
      expect(board.apply(const CommentIssue(41, '   ')).reply, 'Say something first.');

      o = board.apply(const LinkIssue(41, 'https://github.com/lcoleman0422/quantmodel/pull/31'), at: at);
      i = o.board.issue(41)!;
      expect(i.links.single.kind, WorkLinkKind.pr);
      expect(o.reply, 'Linked pull request quantmodel#31 to #41.');
      expect(i.thread.last.text, 'Linked pull request quantmodel#31.');
      expect(o.board.apply(const LinkIssue(41, 'https://github.com/lcoleman0422/quantmodel/pull/31')).reply, '#41 already links it.');
      expect(board.apply(const LinkIssue(41, 'not a link')).reply, 'That is not a web address: not a link');
      expect(o.board.apply(const UnlinkIssue(41, 'https://github.com/lcoleman0422/quantmodel/pull/31')).board.issue(41)!.links, isEmpty);

      o = board.apply(const EditIssue(41, title: 'Probabilities from the surviving paths', priority: 0, reviewer: 'Leo', branch: 'feat/survivors-2'), at: at);
      i = o.board.issue(41)!;
      expect((i.title, i.priority, i.reviewer, i.branch), ('Probabilities from the surviving paths', 0, 'Leo', 'feat/survivors-2'));
      expect(o.reply, 'Changed #41: title, priority → P0, reviewer → Leo, branch → feat/survivors-2.');
      expect(board.apply(const EditIssue(41, title: ' ')).reply, 'An issue needs a title.');
      expect(board.apply(const EditIssue(41, reviewer: '')).board.issue(41)!.reviewer, isNull);
      expect(board.apply(const EditIssue(41, epic: 'QL-E9')).reply, 'No epic QL-E9.');

      o = board.apply(const PauseRun(41), at: at);
      i = o.board.issue(41)!;
      expect((i.running, i.paused), (false, true));
      expect(o.board.running.map((x) => x.id), [52], reason: 'a paused run is not running');
      expect(o.board.apply(const PauseRun(41, pause: false)).board.issue(41)!.running, isTrue);

      o = board.apply(const TakeOver(41), at: at);
      i = o.board.issue(41)!;
      expect((i.assignee, i.status), ('Leo', WorkStatus.doing));
      expect(i.run, isNull);
      expect(i.thread.last.text, 'Leo took it over from builder; feat/survivors has everything so far.');
      expect(i.thread.last.card?.label, 'HANDED OVER');
    });

    test('filing an inbox arrival from its page sorts it; an issue with no epic lands in its project’s inbox', () {
      WorkOutcome o = board.apply(const EditIssue(64, epic: 'QL-E1'));
      expect((o.board.issue(64)!.status, o.board.issue(64)!.epic, o.board.issue(64)!.suggest), (WorkStatus.todo, 'QL-E1', null));

      o = board.apply(const AddIssue(null, 'Look at the 429s', project: 'ES', links: ['https://claude.ai/artifact/DPNMK51PUuCWoeo8YUCucA']), at: at);
      final WorkIssue i = o.board.issue(67)!;
      expect((i.status, i.project, i.epic, i.links.single.kind), (WorkStatus.inbox, 'ES', null, WorkLinkKind.canvas));
      expect(o.reply, 'Filed #67. It waits in the inbox until it is filed.');
      expect(i.thread.single.text, 'Filed in the Estate inbox.');

      o = board.apply(const AddIssue('QL-E1', 'Retry on 429', assignee: 'builder', description: 'Back off and retry.'));
      expect((o.board.issue(67)!.status, o.board.issue(67)!.running, o.board.issue(67)!.description), (WorkStatus.doing, true, 'Back off and retry.'));
      o = board.apply(const AddIssue('QL-E1', 'Later', status: WorkStatus.backlog, assignee: 'me'));
      expect((o.board.issue(67)!.status, o.board.issue(67)!.assignee), (WorkStatus.backlog, 'Leo'));
    });

    test('a stored board never pretends an agent started: only the sample simulates a run', () {
      final WorkBoard stored = WorkBoard(projects: board.projects, epics: board.epics, issues: board.issues, teams: board.teams, nextId: 67);
      WorkOutcome o = stored.apply(const AssignIssue(46, 'builder'));
      expect((o.board.issue(46)!.assignee, o.board.issue(46)!.status, o.board.issue(46)!.run), ('builder', WorkStatus.todo, null));
      o = stored.apply(const AddIssue('QL-E1', 'Retry', assignee: 'builder'));
      expect((o.board.issue(67)!.status, o.board.issue(67)!.run, o.reply), (WorkStatus.todo, null, 'Filed #67. It sits in Todo until you or the builder pick it up.'));
      o = stored.apply(const AnswerAsk(49, 0));
      expect((o.board.issue(49)!.ask, o.reply), (null, 'builder has the answer: “Next kickoff”.'));
      expect(board.apply(const AssignIssue(46, 'builder')).board.issue(46)!.running, isTrue, reason: 'the sample shows how it will look');
    });

    test('every intent says itself as the ops service reads it', () {
      expect(const AddIssue('QL-E1', 'Retry', priority: 1, links: ['https://x.dev']).toJson(), {
        'intent': 'add_issue', 'epic': 'QL-E1', 'title': 'Retry', 'kind': 'feat', 'priority': 1, 'description': '', 'assignee': 'unassigned', 'status': 'todo', 'links': ['https://x.dev'],
      });
      expect(const AddIssue(null, 'Look', project: 'ES').toJson()['project'], 'ES');
      expect(const AddIssue(null, 'Look', project: 'ES').toJson().containsKey('epic'), isFalse);
      expect(const MoveIssue(41, WorkStatus.doing).toJson(), {'intent': 'move_issue', 'id': 41, 'to': 'doing'});
      expect(const EditIssue(41, priority: 0, reviewer: '').toJson(), {'intent': 'edit_issue', 'id': 41, 'priority': 0, 'reviewer': ''});
      expect(const CommentIssue(41, 'hi').toJson(), {'intent': 'comment_issue', 'id': 41, 'text': 'hi'});
      expect(const LinkIssue(41, 'https://x.dev', label: 'X').toJson(), {'intent': 'link_issue', 'id': 41, 'url': 'https://x.dev', 'label': 'X'});
      expect(const PauseRun(41, pause: false).toJson(), {'intent': 'pause_run', 'id': 41, 'pause': false});
      expect(const AddEpic('QL', 'Founders', team: 'product', target: 'Nov 20').toJson()['intent'], 'add_epic');
      expect(const AddProject('World Foundries').toJson(), {'intent': 'add_project', 'name': 'World Foundries'});
      expect(board.apply(const AssignIssue(46, 'builder')).intent, isA<AssignIssue>());
    });

    test('the chat opens an issue, links to one and comments on one, its words kept whole', () {
      WorkOutcome o = boardTurn(board, 'open #41');
      expect((o.issue, o.openIssue, o.reply), (41, true, 'Opened #41.'));
      expect(boardTurn(board, 'show #99').reply, 'No issue #99 on the board.');
      o = boardTurn(board, 'link https://claude.ai/artifact/DPNMK51PUuCWoeo8YUCucA to #60');
      expect(o.reply, '#60 already links it.', reason: 'the sample already links the redesign canvas');
      o = boardTurn(board, 'link https://github.com/lcoleman0422/estate-dashboard/pull/11 to #60');
      expect(o.board.issue(60)!.links.last.kind, WorkLinkKind.pr);
      o = boardTurn(board, 'comment on #41: needs p1 coverage for ml by oct 20', at: at);
      expect(o.board.issue(41)!.thread.last.text, 'needs p1 coverage for ml by oct 20');
    });

    test('a service’s issue reads its description, links, thread, steps and diff', () {
      final WorkBoard? b = WorkBoard.fromJson({
        'object': 'QuantlayWorkV1',
        'projects': [{'key': 'QL', 'name': 'Quantlay'}],
        'epics': [{'key': 'QL-E1', 'title': 'Live mode', 'team': 'ml'}],
        'teams': [{'key': 'ml', 'label': 'ML', 'color': '#7a4e9b'}],
        'people': ['Leo'],
        'agents': ['builder', 'steward'],
        'issues': [
          {
            'id': 7, 'epic': 'QL-E1', 'title': 'Read plays', 'status': 'doing', 'assignee': 'builder', 'description': 'From the feed.',
            'links': [{'url': 'https://github.com/o/r/pull/3', 'kind': 'pr'}, 'https://claude.ai/artifact/abc'],
            'thread': [{'who': 'owner@quantlay.world', 'text': 'Go.', 'at': at}],
            'steps': [{'verb': 'Read', 'what': 'feed.py', 't': '5 s', 'state': 'done'}],
            'diff': ['+a', '-b'], 'reviewer': 'reviewer', 'branch': 'feat/plays', 'cap': 2.0, 'run': {'tool': 'Edit', 'file': 'feed.py', 'paused': true},
          },
        ],
      });
      final WorkIssue i = b!.issue(7)!;
      expect((i.description, i.links.length, i.links.last.kind, i.thread.single.who, i.steps.single.verb, i.reviewer, i.branch, i.cap, i.paused),
          ('From the feed.', 2, WorkLinkKind.canvas, 'owner@quantlay.world', 'Read', 'reviewer', 'feat/plays', 2.0, true));
      expect(i.diff, ['+a', '-b']);
      expect(b.agents, ['builder', 'steward']);
      expect(whoName('owner@quantlay.world'), 'owner');
      expect(whenShort(at, now: DateTime.parse(at).toLocal()), isNot(contains('Oct')));
      expect(whenShort('2026-10-04T10:00:00Z', now: DateTime.parse(at)), 'Oct 4');
    });
  });

  group('the issue page', () {
    testWidgets('a card opens its issue: the run, the change, properties that change it, links, and its thread beside it', (tester) async {
      await pumpConsole(tester, const EstateApp());
      final ConsoleState state = stateOf(tester);
      state.go('work:board:QL');
      await settle(tester, frames: 6);

      await tester.tap(find.text('Sample probabilities from the surviving paths'));
      await settle(tester, frames: 6);
      expect(state.workIssue, 41);
      expect(find.text('Keep the saved paths that agree with the plays so far, renormalize their weights, and read probabilities off the survivors.'), findsOneWidget);
      expect(find.text('pytest tests/live'), findsOneWidget);
      expect(find.text('feat/survivors'), findsWidgets);
      expect(find.text('THE THREAD · #41 WITH BUILDER'), findsOneWidget);
      expect(find.text('Flag it, and queue a re-run on the Spark.'), findsOneWidget);

      // a comment from the thread
      await tester.enterText(fieldHinted('Comment on #41'), 'also cover the overtime case');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await settle(tester);
      expect(state.work.issue(41)!.thread.last.text, 'also cover the overtime case');
      expect(find.text('also cover the overtime case'), findsOneWidget);

      // pause the run, then move it to review from the Status menu
      await tester.tap(find.text('Pause the run'));
      await settle(tester);
      expect(state.work.issue(41)!.paused, isTrue);
      expect(find.text('Resume the run'), findsOneWidget);
      expect(find.text('PAUSED'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('issue-prop-status')));
      await settle(tester);
      await tester.tap(find.text('Review').last);
      await settle(tester);
      expect(state.work.issue(41)!.status, WorkStatus.review);
      expect(find.text('Moved to review.'), findsOneWidget, reason: 'the change is noted in the thread');

      // assign the reviewer from its menu
      await tester.tap(find.byKey(const ValueKey('issue-prop-reviewer')));
      await settle(tester);
      await tester.tap(find.text('Leo (you)').last);
      await settle(tester);
      expect(state.work.issue(41)!.reviewer, 'Leo');

      // a link: the canvas
      await tester.tap(find.byKey(const ValueKey('issue-add-link')));
      await settle(tester);
      await tester.enterText(find.byKey(const ValueKey('link-url')), 'https://claude.ai/artifact/DPNMK51PUuCWoeo8YUCucA');
      await settle(tester);
      expect(find.text('Reads as a canvas'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('link-label')), 'Estate Console Redesign');
      await tester.tap(find.byKey(const ValueKey('link-add')));
      await settle(tester, frames: 6);
      expect(state.work.issue(41)!.links.single.title, 'Estate Console Redesign');
      expect(find.text('Estate Console Redesign'), findsOneWidget);
      expect(find.text('Canvas · claude.ai'), findsOneWidget);

      // back to the board
      await tester.tap(find.byTooltip('Back'));
      await settle(tester, frames: 6);
      expect(state.workIssue, isNull);
      expect(find.byKey(const ValueKey('work-card-41')), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('a mini-card on the portfolio opens its issue; an inbox arrival files from its page', (tester) async {
      await pumpConsole(tester, const EstateApp());
      final ConsoleState state = stateOf(tester);
      state.go('work');
      await settle(tester, frames: 6);
      await tester.tap(find.byKey(const ValueKey('work-mini-43')));
      await settle(tester, frames: 6);
      expect(state.workIssue, 43);
      expect(find.text('Leo holds it; no agent is running on it.').evaluate().isEmpty, isTrue);
      expect(find.text('You hold it; no agent is running on it.'), findsOneWidget);
      expect(find.text('Hand it to the builder'), findsOneWidget);

      state.go('work:issue:64');
      await settle(tester, frames: 6);
      expect(find.text('File under QL-E1'), findsOneWidget);
      await tester.tap(find.text('File under QL-E1'));
      await settle(tester);
      expect(state.work.issue(64)!.status, WorkStatus.todo);
      await unmount(tester);
    });

    testWidgets('the analyst never covers Work: the pane stays the board’s chat', (tester) async {
      await pumpConsole(tester, const EstateApp());
      final ConsoleState state = stateOf(tester);
      state.go('work');
      state.openAnalyst('api');
      await settle(tester, frames: 6);
      expect(find.text('Say it. The board files it.'), findsOneWidget);
      expect(find.byWidgetPredicate((w) => w.runtimeType.toString() == 'AnalystLayer'), findsNothing);
      await unmount(tester);
    });
  });

  group('New', () {
    testWidgets('New → Issue: title, description, epic, priority, the builder and a canvas link; the toast opens it', (tester) async {
      await pumpConsole(tester, const EstateApp());
      final ConsoleState state = stateOf(tester);
      state.go('work');
      await settle(tester, frames: 6);

      // the top bar's New makes work first on Work
      await tester.tap(find.text('New'));
      await settle(tester);
      expect(find.text('NEW · ON THE BOARD'), findsOneWidget);
      expect(find.text('Add a user to a group'), findsOneWidget, reason: 'the quick changes stay under it');
      await tester.tap(find.byKey(const ValueKey('new:work-issue')));
      await settle(tester, frames: 6);
      expect(find.text('New issue'), findsOneWidget);
      expect(find.byKey(const ValueKey('work-new')), findsNothing, reason: 'one New on a wide window');
      final Finder create = find.byKey(const ValueKey('new-work-create'));
      expect(tester.widget<FilledButton>(create).onPressed, isNull, reason: 'a title first');

      await tester.enterText(find.byKey(const ValueKey('new-work-title')), 'Retry on 429');
      await tester.enterText(find.byKey(const ValueKey('new-work-description')), 'Back off, then retry the odds feed.');
      await tester.tap(find.byKey(const ValueKey('new-work-epic')));
      await settle(tester);
      await tester.tap(find.text('QL-E1 · Live mode — match the real game against saved paths').last);
      await settle(tester);
      await tester.tap(find.descendant(of: find.byType(Dialog), matching: find.text('P1')));
      await tester.tap(find.byKey(const ValueKey('new-work-assignee')));
      await settle(tester);
      await tester.tap(find.text('builder · agent').last);
      await settle(tester);
      expect(find.text('The builder starts on it as soon as it is filed.'), findsOneWidget);

      // a bad link is said, not sent
      await tester.enterText(find.byKey(const ValueKey('new-work-links')), 'claude.ai/artifact/x');
      await tester.tap(create);
      await settle(tester);
      expect(find.text('Not a web address: claude.ai/artifact/x'), findsOneWidget);
      expect(state.work.issue(67), isNull);

      await tester.enterText(find.byKey(const ValueKey('new-work-links')), 'https://claude.ai/artifact/DPNMK51PUuCWoeo8YUCucA\nhttps://github.com/lcoleman0422/quantlay/pull/60');
      await tester.tap(create);
      await settle(tester, frames: 6);
      final WorkIssue made = state.work.issue(67)!;
      expect((made.title, made.epic, made.priority, made.assignee, made.status, made.description), ('Retry on 429', 'QL-E1', 1, 'builder', WorkStatus.doing, 'Back off, then retry the odds feed.'));
      expect(made.links.map((l) => l.kind), [WorkLinkKind.canvas, WorkLinkKind.pr]);
      expect(find.text('Filed #67. The builder has started on it.'), findsOneWidget);

      await tester.tap(find.text('Open'));
      await settle(tester, frames: 6);
      expect(state.workIssue, 67);
      expect(find.text('Retry on 429'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('New → Epic and New → Project; a Todo column’s + starts an issue there', (tester) async {
      await pumpConsole(tester, const EstateApp());
      final ConsoleState state = stateOf(tester);
      state.go('work');
      await settle(tester, frames: 6);

      await tester.tap(find.text('New'));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('new:work-project')));
      await settle(tester, frames: 6);
      await tester.enterText(find.byKey(const ValueKey('new-work-title')), 'Axis Learning');
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('new-work-create')));
      await settle(tester, frames: 6);
      expect(state.work.project('AL')?.name, 'Axis Learning');

      // the new project's card sits below the fold
      final Finder addEpic = find.byTooltip('New epic in Axis Learning');
      await tester.scrollUntilVisible(addEpic, 300, scrollable: find.descendant(of: find.byType(Portfolio), matching: find.byType(Scrollable)).first);
      await settle(tester);
      await tester.tap(addEpic);
      await settle(tester, frames: 6);
      expect(find.text('New epic'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('new-work-title')), 'Prod accounts');
      await tester.enterText(find.byKey(const ValueKey('new-work-target')), 'Oct 20');
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('new-work-create')));
      await settle(tester, frames: 6);
      expect((state.work.epic('AL-E1')?.title, state.work.epic('AL-E1')?.target), ('Prod accounts', 'Oct 20'));

      state.openWorkBoard('SB', epic: 'SB-E1');
      await settle(tester, frames: 6);
      await tester.tap(find.byKey(const ValueKey('work-add-todo')));
      await settle(tester, frames: 6);
      await tester.enterText(find.byKey(const ValueKey('new-work-title')), 'Proof stream retries');
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('new-work-create')));
      await settle(tester, frames: 6);
      final WorkIssue made = state.work.issues.last;
      expect((made.title, made.epic, made.status), ('Proof stream retries', 'SB-E1', WorkStatus.todo));
      expect(find.byKey(ValueKey('work-card-${made.id}')), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('a phone: the issue page and the New form fit 390 wide', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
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
      state.go('work:issue:41');
      await settle(tester, frames: 6);
      expect(tester.takeException(), isNull);
      expect(find.text('Sample probabilities from the surviving paths'), findsOneWidget);

      state.closeWorkIssue();
      await settle(tester, frames: 6);
      await tester.tap(find.byKey(const ValueKey('work-new')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('new:work-issue')));
      await settle(tester, frames: 6);
      expect(tester.takeException(), isNull);
      expect(find.text('New issue'), findsOneWidget);
      await unmount(tester);
    });
  });

  group('the stored board', () {
    late List<http.Request> requests;
    late Map<String, dynamic> stored;
    late int refuse;

    http.Response json(Object body, [int status = 200]) => http.Response(jsonEncode(body), status, headers: const {'content-type': 'application/json'});
    Map<String, dynamic> boardJson({List<Map<String, dynamic>> issues = const []}) => {
          'object': 'QuantlayWorkV1',
          'projects': [{'key': 'QL', 'name': 'Quantlay Sports', 'color': '#9a4a26', 'health': 'On track'}],
          'epics': [{'key': 'QL-E1', 'project': 'QL', 'title': 'Live mode', 'team': 'ml', 'target': 'Oct 18'}],
          'teams': [{'key': 'ml', 'label': 'ML', 'color': '#7a4e9b'}],
          'people': ['Leo'],
          'agents': ['builder', 'reviewer'],
          'issues': issues,
          'nextId': 1 + issues.length,
        };

    ConsoleState connected() {
      requests = [];
      refuse = 0;
      stored = boardJson();
      final MockClient client = MockClient((request) async {
        requests.add(request);
        switch (request.url.path) {
          case '/api/work':
            return json(stored);
          case '/api/work/intents':
            if (refuse > 0) {
              refuse--;
              return json({'refusal': 'ACCESS_JWT_MISSING'}, 401);
            }
            final Map<String, dynamic> body = (jsonDecode(request.body) as Map).cast<String, dynamic>();
            if (body['intent'] == 'add_issue') {
              stored = boardJson(issues: [
                {'id': 1, 'epic': body['epic'], 'title': body['title'], 'status': 'todo', 'assignee': 'unassigned', 'thread': [{'who': 'board', 'text': 'Filed under QL-E1.', 'at': at}]},
              ]);
            }
            return json({'board': stored, 'reply': 'ok'});
        }
        return http.Response('no such route', 404);
      });
      return ConsoleState()..api = OpsApi('/api', client: client);
    }

    test('a stored board replaces the sample; a change goes to the service and its board comes back', () async {
      final ConsoleState state = connected();
      addTearDown(state.dispose);
      await state.loadWork();
      expect((state.workLive, state.work.sample, state.work.projects.single.key), (true, false, 'QL'));
      expect(state.workThread.single.text, 'This is the stored board: 1 project, 1 epic, 0 open issues. What you add here is kept.');

      state.workDo(const AddIssue('QL-E1', 'Retry on 429'));
      expect(state.work.issue(1)?.title, 'Retry on 429', reason: 'applied at once');
      await pumpEventQueue();
      final http.Request sent = requests.lastWhere((r) => r.url.path == '/api/work/intents');
      expect(jsonDecode(sent.body), containsPair('intent', 'add_issue'));
      expect(state.work.issue(1)!.thread.single.text, 'Filed under QL-E1.', reason: 'the service’s board replaced the guess');
    });

    test('a refusal is said and the stored board is read again', () async {
      final ConsoleState state = connected();
      addTearDown(state.dispose);
      await state.loadWork();
      refuse = 1;
      state.workDo(const AddIssue('QL-E1', 'Retry on 429'));
      expect(state.work.issue(1), isNotNull);
      await pumpEventQueue();
      expect(state.toast, 'Not saved · Sign in through Cloudflare Access to act');
      expect(state.work.issue(1), isNull, reason: 'the stored board, read again, does not have it');
    });

    test('a service with no work store keeps the sample and says why', () async {
      final ConsoleState state = ConsoleState()..api = OpsApi('/api', client: MockClient((_) async => http.Response('', 404)));
      addTearDown(state.dispose);
      await state.loadWork();
      expect((state.workLive, state.work.sample, state.workWhy), (false, true, 'HTTP 404'));
      state.workDo(const CommentIssue(41, 'kept here'));
      expect(state.work.issue(41)!.thread.last.text, 'kept here');
    });
  });
}
