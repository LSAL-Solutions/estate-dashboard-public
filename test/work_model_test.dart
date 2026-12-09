import 'package:estate_dashboard/console/model/work.dart';
import 'package:estate_dashboard/console/model/work_commands.dart';
import 'package:estate_dashboard/console/model/work_fixtures.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const WorkBoard board = WorkFixtures.board;

  test('the sample board prints the canvas’s numbers: the portfolio, the board and the day', () {
    final WorkCounts ql = board.countsOfProject('QL');
    expect('${ql.open} open · ${ql.done} done', '11 open · 18 done');
    String epic(String key) {
      final WorkCounts c = board.countsOf(board.epic(key)!);
      return '${c.done}/${c.total}';
    }

    expect([epic('QL-E1'), epic('QL-E2'), epic('QL-E3'), epic('QL-E4')], ['6/10', '3/6', '8/10', '1/3']);
    for (final (key, open, done) in [('SB', 3, 4), ('LR', 5, 6), ('ES', 4, 3)]) {
      final WorkCounts c = board.countsOfProject(key);
      expect((c.open, c.done), (open, done), reason: key);
    }
    expect(board.running.map((i) => i.id), [41, 52]);
    expect(board.asks.map((i) => i.id), [49, 62]);
    expect(board.inbox.map((i) => i.id), [64, 65, 66]);
    expect(board.costToday.toStringAsFixed(2), '1.54');
    // Quantlay's board: INBOX 2 · TODO 3 · IN PROGRESS 3 · REVIEW 2
    List<int> column(WorkStatus s) => [for (final i in board.issues) if (i.project == 'QL' && i.status == s) i.id];
    expect([column(WorkStatus.inbox), column(WorkStatus.todo), column(WorkStatus.doing), column(WorkStatus.review)], [
      [64, 65],
      [43, 46, 50],
      [41, 45, 49],
      [42, 48],
    ]);
    expect(board.teamsOf('QL').map((t) => t.label), ['ML', 'Web', 'Product']);
  });

  test('telling the board adds a project, an epic and an issue, each on one sequence', () {
    WorkOutcome o = boardTurn(board, 'add project “World Foundries”');
    expect(o.board.project('WF')?.name, 'World Foundries');
    expect((o.card?.label, o.openProject, o.showBoard), ('ADDED · PROJECT WF', 'WF', false));

    o = boardTurn(board, 'add epic “Founding supporters” to Quantlay for product by nov 20');
    expect(o.reply, 'Added it to Quantlay Sports.');
    expect(o.card?.label, 'ADDED · EPIC QL-E5');
    expect(o.card?.meta, 'Quantlay Sports · Product · by Nov 20');
    expect(o.board.epic('QL-E5')?.target, 'Nov 20');
    expect(o.expand, 'QL-E5');
    expect(boardTurn(board, 'add epic “X” to nowhere').reply, startsWith('Which project?'));

    o = boardTurn(board, 'add bug “Retry on 429” to QL-E1 p1');
    expect(o.reply, 'Filed #67. It sits in Todo until you or the builder pick it up.');
    final WorkIssue added = o.board.issue(67)!;
    expect((added.kind, added.priority, added.status, added.epic), (WorkKind.fix, 1, WorkStatus.todo, 'QL-E1'));
    expect(o.board.nextId, 68);
    expect(o.board.countsOf(o.board.epic('QL-E1')!).total, 11);
    expect(boardTurn(board, 'add issue “Y” to QL-E9').reply, startsWith('Which epic?'));
  });

  test('moving, assigning and answering change the board as the canvas does', () {
    WorkOutcome o = boardTurn(board, 'move #48 to done');
    expect(o.reply, 'Moved #48 to done.');
    expect(o.board.issue(48)!.status, WorkStatus.done, reason: 'a finished issue stays on the board, its thread kept');
    expect(o.board.countsOf(o.board.epic('QL-E3')!).done, 9);
    expect(boardTurn(board, 'move #48 to somewhere').reply, 'Move it where? backlog, todo, in progress, review or done.');
    expect(boardTurn(board, 'move #64 to todo').reply, '#64 is still in the inbox. File it under an epic first.');
    expect(boardTurn(board, 'move #99 to done').reply, 'No issue #99 on the board.');
    // anywhere but in progress drops the run and the question
    expect(boardTurn(board, 'move #41 to review').board.issue(41)!.run, isNull);

    o = boardTurn(board, 'assign #46 to builder');
    expect(o.reply, '#46 is with builder.');
    expect((o.board.issue(46)!.status, o.board.issue(46)!.run?.tool), (WorkStatus.doing, 'Read'));
    expect(boardTurn(board, 'assign #46 to me').board.issue(46)!.assignee, 'Leo');

    o = boardTurn(board, '#49: next');
    expect(o.echo, '#49: Next kickoff');
    expect(o.board.issue(49)!.ask, isNull);
    expect(o.board.issue(49)!.running, isTrue);
    expect(o.board.issue(49)!.run?.file, 'next kickoff');
    expect(boardTurn(board, '#62: 3').echo, '#62: Both');
    expect(boardTurn(board, '#62: maybe').reply, 'I couldn’t match that to a waiting question.');
    // an answer is read before "what waits", whatever its words
    expect(boardTurn(board, '#62: needs both').reply, 'I couldn’t match that to a waiting question.');
  });

  test('asking the board reads it: what waits, show, status, and what it can do', () {
    expect(boardTurn(board, 'what waits on me?').reply, '#49 · Which game leads the page on a phone?\n#62 · NATS holds 71% of its limit. Which way?\nAnswer on the Board, or reply “#49: Next kickoff”.');
    WorkOutcome o = boardTurn(board, 'show SB-E1');
    expect((o.reply, o.openProject, o.openEpic, o.showBoard), ('Opened SB-E1 as a board.', 'SB', 'SB-E1', true));
    o = boardTurn(board, 'show Quantlay');
    expect((o.reply, o.openProject, o.openEpic), ('Opened Quantlay Sports as a board.', 'QL', null));
    expect(boardTurn(board, 'show ml').team, 'ml');
    expect(boardTurn(board, 'show everything').portfolio, isTrue);
    expect(boardTurn(board, 'status of Quantlay').reply, 'Quantlay Sports: on track. 4 epics, 11 open, 18 done; 3 in progress, 2 in review.');
    expect(boardTurn(board, 'hello').reply, startsWith('I can add, move, assign and show.'));
  });

  test('filing an inbox arrival puts it under the suggested epic as a fix in todo', () {
    final WorkOutcome o = board.apply(const FileIssue(64));
    expect(o.reply, 'Filed #64 under QL-E1.');
    final WorkIssue i = o.board.issue(64)!;
    expect((i.status, i.epic, i.kind, i.suggest), (WorkStatus.todo, 'QL-E1', WorkKind.fix, null));
    expect(o.card?.label, 'FILED · TODO');
    expect(board.apply(const FileIssue(41)).reply, 'No #41 in the inbox.');
  });

  test('a service’s board reads from the contract, and anything else is refused', () {
    final WorkBoard? b = WorkBoard.fromJson({
      'object': 'QuantlayWorkV1',
      'projects': [{'key': 'QL', 'name': 'Quantlay Sports', 'color': '#9a4a26', 'health': 'On track'}],
      'epics': [{'key': 'QL-E1', 'title': 'Live mode', 'team': 'ml', 'target': 'Oct 18', 'baseDone': 6}],
      'issues': [
        {'id': 41, 'epic': 'QL-E1', 'title': 'Survivors', 'kind': 'feat', 'pri': 'P1', 'status': 'doing', 'assignee': 'builder', 'age': '3h', 'run': {'tool': 'Edit', 'file': 'a.py'}, 'cost': 0.42},
        {'id': 49, 'epic': 'QL-E1', 'title': 'Phone', 'status': 'doing', 'ask': {'q': 'Which?', 'options': ['A', 'B']}},
      ],
      'teams': [{'key': 'ml', 'label': 'ML', 'color': '#7a4e9b'}],
    });
    expect(b, isNotNull);
    expect((b!.nextId, b.issue(41)!.priority, b.issue(41)!.project, b.issue(41)!.running), (50, 1, 'QL', true));
    expect(b.issue(49)!.ask?.options, ['A', 'B']);
    expect(b.sample, isFalse);
    expect(b.agents, ['estate-ops'], reason: 'a board that names no agents');
    expect(WorkBoard.fromJson({'object': 'QuantlayEstateV1'}), isNull);
  });
}
