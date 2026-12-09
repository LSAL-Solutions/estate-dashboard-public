import 'work.dart';

/// The Work board's sample: the canvas's own seed data (board 12), so the destination can be
/// read and tried before a service sends a board. Every number the boards print comes from
/// here: Quantlay 11 open · 18 done, the Board's INBOX 2 · TODO 3 · IN PROGRESS 3 · REVIEW 2,
/// 2 running, 2 waiting on you, $1.54 today.
class WorkFixtures {
  const WorkFixtures._();

  static const List<WorkTeam> teams = [
    WorkTeam('product', 'Product', '#2a7f8c'),
    WorkTeam('ml', 'ML', '#7a4e9b'),
    WorkTeam('web', 'Web', '#2f5f8a'),
    WorkTeam('platform', 'Platform', '#5b7f2a'),
    WorkTeam('ops', 'Ops crew', '#9a7426'),
  ];

  static const List<WorkProject> projects = [
    WorkProject(key: 'QL', name: 'Quantlay Sports', color: '#9a4a26', health: 'On track', lead: 'Leo', namespace: 'quantlay-lab'),
    WorkProject(key: 'SB', name: 'StateBlock', color: '#2f5f8a', health: 'On track', lead: 'Leo'),
    WorkProject(key: 'LR', name: 'Live résumé', color: '#2a7f8c', health: 'At risk', lead: 'Leo'),
    WorkProject(key: 'ES', name: 'Estate', color: '#4a4740', health: 'Watch', lead: 'Leo'),
  ];

  static const List<WorkEpic> epics = [
    WorkEpic(key: 'QL-E1', project: 'QL', title: 'Live mode — match the real game against saved paths', team: 'ml', target: 'Oct 18', baseDone: 6),
    WorkEpic(key: 'QL-E2', project: 'QL', title: 'Conditioned hypervolumes as channels', team: 'ml', target: 'Oct 30', baseDone: 3),
    WorkEpic(key: 'QL-E3', project: 'QL', title: 'One landing page for every game', team: 'web', target: 'Oct 11', baseDone: 8),
    WorkEpic(key: 'QL-E4', project: 'QL', title: 'Ask Quantlay launches sims from chat', team: 'product', target: 'Nov 8', baseDone: 1),
    WorkEpic(key: 'SB-E1', project: 'SB', title: 'Live chat demo with proof of environment', team: 'product', target: 'Oct 24', baseDone: 4),
    WorkEpic(key: 'SB-E2', project: 'SB', title: 'No-setup sandbox per visitor', team: 'platform', target: 'Nov 15'),
    WorkEpic(key: 'LR-E1', project: 'LR', title: 'The chapters, research to agent flows', team: 'web', target: 'Oct 20', baseDone: 5),
    WorkEpic(key: 'LR-E2', project: 'LR', title: 'Outreach flow — find the role, write the manager', team: 'ops', target: 'Nov 1', baseDone: 1),
    WorkEpic(key: 'ES-E1', project: 'ES', title: 'The analyst on omni', team: 'ops', target: 'Oct 16', baseDone: 2),
    WorkEpic(key: 'ES-E2', project: 'ES', title: 'NATS memory headroom', team: 'platform', target: 'Oct 9', baseDone: 1),
    WorkEpic(key: 'ES-E3', project: 'ES', title: 'Price a rented B300 against the Spark', team: 'platform', target: 'Oct 31'),
  ];

  static const List<WorkIssue> issues = [
    WorkIssue(
      id: 41,
      epic: 'QL-E1',
      project: 'QL',
      title: 'Sample probabilities from the surviving paths',
      kind: WorkKind.feat,
      priority: 1,
      status: WorkStatus.doing,
      assignee: 'builder',
      age: '3h',
      run: WorkRun('Edit', 'sim/live/survivors.py'),
      added: 62,
      deleted: 9,
      cost: 0.42,
      cap: 2,
      reviewer: 'reviewer',
      branch: 'feat/survivors',
      description: 'Keep the saved paths that agree with the plays so far, renormalize their weights, and read probabilities off the survivors.',
      steps: [
        WorkStep('Read', 'sim/live/paths.py, sim/live/index.py', '12 s', 'done'),
        WorkStep('Plan', 'Filter saved paths by the plays so far, renormalize over the survivors, flag when none survive.', '40 s', 'done'),
        WorkStep('Edit', 'sim/live/survivors.py   +48 −6', '2 min', 'done'),
        WorkStep('Edit', 'sim/live/__init__.py   +2 −0', '8 s', 'done'),
        WorkStep('Edit', 'tests/live/test_survivors.py   +12 −3', '1 min', 'done'),
        WorkStep('Run', 'pytest tests/live', 'running', 'running'),
        WorkStep('Open', 'a pull request for the reviewer', 'next', 'pending'),
      ],
      diff: [
        ' from .paths import SavedPath',
        ' ',
        '+class NoSurvivors(Exception):',
        '+    """No saved path agrees with the plays so far."""',
        '+',
        ' def survivors(paths, plays):',
        '-    return paths',
        '+    keep = [p for p in paths if p.agrees_with(plays)]',
        '+    if not keep:',
        '+        raise NoSurvivors(len(plays))',
        '+    total = sum(p.weight for p in keep)',
        '+    return [p.reweighted(p.weight / total) for p in keep]',
      ],
      thread: [
        BoardMessage('builder', 'Starting #41. I’ll filter the saved paths by the plays so far and renormalize the weights over what survives.'),
        BoardMessage('builder', 'One question before I write it: when no path survives, fall back to a full re-run, or flag it?'),
        BoardMessage('you', 'Flag it, and queue a re-run on the Spark.'),
        BoardMessage('builder', 'Raising NoSurvivors and queueing a re-run job. Tests are running now.', card: BoardCard('DECISION · LOGGED TO QL-E1', 'No survivors → flag, queue a re-run', 'you · 2h ago')),
      ],
    ),
    WorkIssue(id: 42, reviewer: 'reviewer', epic: 'QL-E1', project: 'QL', title: 'Read plays from the Odds API v4 scores feed', kind: WorkKind.feat, priority: 1, status: WorkStatus.review, assignee: 'builder', age: '1d', checks: ['types', 'tests', 'lint'], added: 88, deleted: 4, cost: 0.27),
    WorkIssue(id: 43, epic: 'QL-E1', project: 'QL', title: 'Index saved paths by game state', kind: WorkKind.feat, priority: 2, status: WorkStatus.todo, assignee: 'Leo', age: '2d'),
    WorkIssue(id: 44, epic: 'QL-E1', project: 'QL', title: 'Backfill last season’s saved paths', kind: WorkKind.chore, priority: 2, status: WorkStatus.backlog, assignee: 'unassigned', age: '6d'),
    WorkIssue(id: 45, epic: 'QL-E2', project: 'QL', title: 'Channel schema for hypervolumes in the tensor', kind: WorkKind.feat, priority: 1, status: WorkStatus.doing, assignee: 'Leo', age: '1d'),
    WorkIssue(id: 46, epic: 'QL-E2', project: 'QL', title: 'Condition builder writes channels', kind: WorkKind.feat, priority: 1, status: WorkStatus.todo, assignee: 'unassigned', age: '3d'),
    WorkIssue(id: 47, epic: 'QL-E2', project: 'QL', title: 'Retire “script” from the interface', kind: WorkKind.chore, priority: 2, status: WorkStatus.backlog, assignee: 'unassigned', age: '5d'),
    WorkIssue(id: 48, reviewer: 'reviewer', epic: 'QL-E3', project: 'QL', title: 'Fold game-of-the-week into the games list', kind: WorkKind.feat, priority: 1, status: WorkStatus.review, assignee: 'builder', age: '14h', checks: ['tsc', 'tests', 'lint'], added: 140, deleted: 212, cost: 0.31),
    WorkIssue(id: 49, epic: 'QL-E3', project: 'QL', title: 'Phone layout for the single landing page', kind: WorkKind.feat, priority: 2, status: WorkStatus.doing, assignee: 'builder', age: '16h', ask: WorkAsk('Which game leads the page on a phone?', ['Next kickoff', 'Most conditions built', 'Your saved game']), cost: 0.09),
    WorkIssue(id: 50, epic: 'QL-E4', project: 'QL', title: 'Tool: launch a sim from an Ask turn', kind: WorkKind.feat, priority: 1, status: WorkStatus.todo, assignee: 'Leo', age: '4d'),
    WorkIssue(id: 51, epic: 'QL-E4', project: 'QL', title: 'Show a sim’s ETA on the Spark before it runs', kind: WorkKind.feat, priority: 2, status: WorkStatus.backlog, assignee: 'unassigned', age: '9d'),
    WorkIssue(id: 52, epic: 'SB-E1', project: 'SB', title: 'Stream the environment proof beside the chat', kind: WorkKind.feat, priority: 1, status: WorkStatus.doing, assignee: 'builder', age: '1h', run: WorkRun('Write', 'web/proof/stream.ts'), added: 31, deleted: 0, cost: 0.19),
    WorkIssue(id: 53, epic: 'SB-E1', project: 'SB', title: 'One closing line: call when you want to spend', kind: WorkKind.chore, priority: 2, status: WorkStatus.review, assignee: 'Leo', age: '2d', checks: ['lint'], added: 6, deleted: 14),
    WorkIssue(id: 54, epic: 'SB-E2', project: 'SB', title: 'An ephemeral namespace per visitor', kind: WorkKind.feat, priority: 1, status: WorkStatus.backlog, assignee: 'unassigned', age: '8d'),
    WorkIssue(id: 55, epic: 'LR-E1', project: 'LR', title: 'Chapter: the estate dashboard', kind: WorkKind.feat, priority: 1, status: WorkStatus.todo, assignee: 'Leo', age: '2d'),
    WorkIssue(id: 56, epic: 'LR-E1', project: 'LR', title: 'Chapter: the agent harness', kind: WorkKind.feat, priority: 1, status: WorkStatus.backlog, assignee: 'unassigned', age: '5d'),
    WorkIssue(id: 57, reviewer: 'reviewer', epic: 'LR-E1', project: 'LR', title: 'The magazine issue as the landing', kind: WorkKind.feat, priority: 2, status: WorkStatus.review, assignee: 'builder', age: '3d', checks: ['tsc', 'lint'], added: 96, deleted: 40, cost: 0.22),
    WorkIssue(id: 58, epic: 'LR-E2', project: 'LR', title: 'Match open roles to the résumé', kind: WorkKind.feat, priority: 1, status: WorkStatus.todo, assignee: 'unassigned', age: '4d'),
    WorkIssue(id: 59, epic: 'LR-E2', project: 'LR', title: 'Draft the note: live résumé first, then apply', kind: WorkKind.feat, priority: 2, status: WorkStatus.backlog, assignee: 'unassigned', age: '4d'),
    WorkIssue(
      id: 60,
      epic: 'ES-E1',
      project: 'ES',
      title: 'The analyst cites each fact it reads',
      kind: WorkKind.feat,
      priority: 1,
      status: WorkStatus.doing,
      assignee: 'Leo',
      age: '1d',
      reviewer: 'reviewer',
      description: 'Every number in the analyst’s answer names the reading it came from, and the reading opens on the map.',
      links: [WorkLink('https://claude.ai/artifact/DPNMK51PUuCWoeo8YUCucA', label: 'Estate Console Redesign')],
    ),
    WorkIssue(id: 61, epic: 'ES-E1', project: 'ES', title: 'Policy file: what the analyst may restart', kind: WorkKind.feat, priority: 1, status: WorkStatus.todo, assignee: 'unassigned', age: '3d'),
    WorkIssue(id: 62, epic: 'ES-E2', project: 'ES', title: 'NATS at 71% of its memory limit', kind: WorkKind.fix, priority: 1, status: WorkStatus.doing, assignee: 'releaser', age: '5h', ask: WorkAsk('NATS holds 71% of its limit. Which way?', ['Raise the limit to 2 GiB', 'Trim retention to 24 h', 'Both']), cost: 0.04),
    WorkIssue(id: 63, epic: 'ES-E3', project: 'ES', title: 'Time one full matchup sim on a rented B300', kind: WorkKind.chore, priority: 2, status: WorkStatus.backlog, assignee: 'unassigned', age: '7d'),
    WorkIssue(id: 64, project: 'QL', title: 'Readiness probe failed · quantmodel-prod', kind: WorkKind.alert, priority: 1, status: WorkStatus.inbox, assignee: 'from the estate', age: '19:32Z', suggest: 'QL-E1'),
    WorkIssue(id: 65, project: 'QL', title: 'Startup probe failed · quantlay-live-lab', kind: WorkKind.alert, priority: 2, status: WorkStatus.inbox, assignee: 'from the estate', age: '19:21Z', suggest: 'QL-E1'),
    WorkIssue(id: 66, project: 'ES', title: 'Nameserver limit exceeded ×5 · kube-system', kind: WorkKind.alert, priority: 2, status: WorkStatus.inbox, assignee: 'from the estate', age: '19:49Z', suggest: 'ES-E2'),
  ];

  static const WorkBoard board = WorkBoard(projects: projects, epics: epics, issues: issues, teams: teams, nextId: 67, sample: true, agents: ['builder', 'reviewer', 'releaser', 'triage']);

  /// The board's first word in its thread.
  static const BoardMessage greeting = BoardMessage('board',
      'Morning, Leo. 4 projects, 11 epics. Builder is running on #41 and #52. Two things wait on you: #49 and #62 — answer them on the Board, or here.');
}
