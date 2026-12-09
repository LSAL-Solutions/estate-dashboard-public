/// The Work board: projects → epics → issues, worked by people and agents, the way the
/// "Estate Console Redesign" canvas draws it (boards 12–19). One immutable board and a pure
/// reducer: every change is an intent applied to the board, so the board's chat, its buttons
/// and (later) the ops service all move it the same way. The contract is the JSON these classes
/// read (`QuantlayWorkV1`); until a service sends one, the console shows the boards' own sample
/// (work_fixtures.dart) and says so.
library;

/// Where an issue is in its life. The board's columns read inbox, todo, in progress, review;
/// backlog and done are counted beside them.
enum WorkStatus {
  inbox('INBOX'),
  backlog('BACKLOG'),
  todo('TODO'),
  doing('IN PROGRESS'),
  review('REVIEW'),
  done('DONE');

  const WorkStatus(this.label);
  final String label;

  static WorkStatus parse(Object? v) => WorkStatus.values.where((s) => s.name == v?.toString().toLowerCase()).firstOrNull ?? WorkStatus.backlog;
}

/// What kind of change an issue is; an alert is an arrival from the estate, not yet sorted.
enum WorkKind {
  feat,
  fix,
  chore,
  alert;

  String get label => name.toUpperCase();
  static WorkKind parse(Object? v) => WorkKind.values.where((k) => k.name == v?.toString().toLowerCase()).firstOrNull ?? WorkKind.feat;
}

/// A lane of work: who carries it and the colour it wears.
class WorkTeam {
  const WorkTeam(this.key, this.label, this.color);
  final String key;
  final String label;

  /// `#rrggbb`.
  final String color;

  factory WorkTeam.fromJson(Map<String, dynamic> j) => WorkTeam(j['key'].toString(), j['label']?.toString() ?? j['key'].toString(), j['color']?.toString() ?? '#6e6a63');
}

/// A project: a key (two or three capitals), its name, colour and health in a word.
class WorkProject {
  const WorkProject({required this.key, required this.name, required this.color, required this.health, this.lead, this.namespace});
  final String key;
  final String name;
  final String color;

  /// On track, At risk, Watch, New.
  final String health;
  final String? lead;

  /// The estate namespace the project runs in, when it has one.
  final String? namespace;

  factory WorkProject.fromJson(Map<String, dynamic> j) => WorkProject(
        key: j['key'].toString(),
        name: j['name']?.toString() ?? j['key'].toString(),
        color: j['color']?.toString() ?? '#6e5b8a',
        health: j['health']?.toString() ?? 'New',
        lead: j['lead']?.toString(),
        namespace: j['namespace']?.toString(),
      );
}

/// An epic: a piece of a project with a team, a target and the issues done before the board
/// counted them one by one (`baseDone`).
class WorkEpic {
  const WorkEpic({required this.key, required this.project, required this.title, required this.team, required this.target, this.baseDone = 0});
  final String key;
  final String project;
  final String title;
  final String team;

  /// A date in words ("Oct 18"), or "—" when it has none.
  final String target;
  final int baseDone;

  WorkEpic copyWith({String? target, int? baseDone}) => WorkEpic(key: key, project: project, title: title, team: team, target: target ?? this.target, baseDone: baseDone ?? this.baseDone);

  factory WorkEpic.fromJson(Map<String, dynamic> j) => WorkEpic(
        key: j['key'].toString(),
        project: j['project']?.toString() ?? j['key'].toString().split('-').first,
        title: j['title']?.toString() ?? '',
        team: j['team']?.toString() ?? 'product',
        target: j['target']?.toString() ?? '—',
        baseDone: (j['baseDone'] as num?)?.round() ?? 0,
      );
}

/// What an agent is doing on an issue right now: the tool and the file it holds, and whether you
/// paused it there.
class WorkRun {
  const WorkRun(this.tool, this.file, {this.paused = false});
  final String tool;
  final String file;
  final bool paused;

  static WorkRun? fromJson(Object? j) => j is Map ? WorkRun(j['tool']?.toString() ?? 'Run', j['file']?.toString() ?? '', paused: j['paused'] == true) : null;
}

/// One step of an agent's run on an issue (board 15's timeline): what it did, to what, how long
/// it took, and where it is: done, running, paused, yours (handed over) or pending.
class WorkStep {
  const WorkStep(this.verb, this.what, this.t, this.state);
  final String verb;
  final String what;
  final String t;
  final String state;

  factory WorkStep.fromJson(Map<String, dynamic> j) => WorkStep(j['verb']?.toString() ?? '', j['what']?.toString() ?? '', j['t']?.toString() ?? '', j['state']?.toString() ?? 'done');
}

/// What a link on an issue points at, read from its address when it is not said.
enum WorkLinkKind {
  canvas('Canvas'),
  pr('Pull request'),
  run('CI run'),
  doc('Doc'),
  link('Link');

  const WorkLinkKind(this.label);
  final String label;

  static WorkLinkKind parse(Object? v) => WorkLinkKind.values.where((k) => k.name == v?.toString().toLowerCase()).firstOrNull ?? WorkLinkKind.link;

  /// A claude.ai artifact or a Figma file is a canvas; a GitHub pull request or Actions run is
  /// one; Google Docs, Notion and Markdown are docs; anything else is a link.
  static WorkLinkKind of(String url) {
    final Uri? u = Uri.tryParse(url);
    final String host = u?.host.toLowerCase() ?? '';
    final String path = u?.path ?? '';
    if ((host == 'claude.ai' && path.contains('/artifact/')) || host.endsWith('figma.com')) return WorkLinkKind.canvas;
    if (host == 'github.com' && RegExp(r'^/[^/]+/[^/]+/pull/\d+').hasMatch(path)) return WorkLinkKind.pr;
    if (host == 'github.com' && path.contains('/actions/runs/')) return WorkLinkKind.run;
    if (host == 'docs.google.com' || host.endsWith('notion.so') || host.endsWith('notion.site') || path.endsWith('.md')) return WorkLinkKind.doc;
    return WorkLinkKind.link;
  }
}

/// A link on an issue: a design canvas, a pull request, a run, a doc.
class WorkLink {
  const WorkLink(this.url, {this.label, this.said});
  final String url;

  /// What it is called; without one, a name read from the address.
  final String? label;

  /// The kind the service said, when it said one.
  final WorkLinkKind? said;

  WorkLinkKind get kind => said ?? WorkLinkKind.of(url);

  /// The label, or `estate-dashboard#9` for a pull request, else the host and the path's tail.
  String get title {
    if (label != null && label!.trim().isNotEmpty) return label!.trim();
    final Uri? u = Uri.tryParse(url);
    if (u == null || u.host.isEmpty) return url;
    final List<String> segs = [for (final s in u.pathSegments) if (s.isNotEmpty) s];
    if (kind == WorkLinkKind.pr && segs.length >= 4) return '${segs[1]}#${segs[3]}';
    if (u.host == 'claude.ai' && segs.isNotEmpty) return 'artifact ${segs.last.length > 8 ? segs.last.substring(0, 8) : segs.last}';
    return segs.isEmpty ? u.host : '${u.host} · ${segs.last}';
  }

  static WorkLink? fromJson(Object? j) {
    if (j is String && j.isNotEmpty) return WorkLink(j);
    if (j is! Map || j['url'] == null) return null;
    return WorkLink(j['url'].toString(), label: j['label']?.toString(), said: j['kind'] == null ? null : WorkLinkKind.parse(j['kind']));
  }

  Map<String, dynamic> toJson() => {'url': url, 'label': ?label, 'kind': kind.name};
}

/// A question an agent waits on: the question and the answers it can take.
class WorkAsk {
  const WorkAsk(this.question, this.options);
  final String question;
  final List<String> options;

  static WorkAsk? fromJson(Object? j) => j is Map ? WorkAsk(j['q']?.toString() ?? j['question']?.toString() ?? '', [for (final o in (j['options'] ?? j['opts']) as List? ?? const []) o.toString()]) : null;
}

/// One issue on the board. In the inbox it has no epic yet, only a project and the epic triage
/// suggests for it.
class WorkIssue {
  const WorkIssue({
    required this.id,
    required this.project,
    required this.title,
    required this.kind,
    required this.priority,
    required this.status,
    required this.assignee,
    required this.age,
    this.epic,
    this.run,
    this.ask,
    this.checks = const [],
    this.added,
    this.deleted,
    this.cost,
    this.suggest,
    this.description = '',
    this.links = const [],
    this.thread = const [],
    this.steps = const [],
    this.diff = const [],
    this.reviewer,
    this.branch,
    this.cap,
  });

  final int id;
  final String? epic;
  final String project;
  final String title;
  final WorkKind kind;

  /// 0–3, read as P0–P3.
  final int priority;
  final WorkStatus status;

  /// "Leo", an agent's name, "unassigned", or "from the estate".
  final String assignee;

  /// "3h", "1d", "19:32Z", "now".
  final String age;
  final WorkRun? run;
  final WorkAsk? ask;
  final List<String> checks;
  final int? added;
  final int? deleted;

  /// Dollars spent on it today, when an agent works it.
  final double? cost;

  /// For an inbox item: the epic triage would file it under.
  final String? suggest;

  /// What it is, in a few sentences.
  final String description;

  /// What it points at: design canvases, pull requests, runs, docs.
  final List<WorkLink> links;

  /// Its comments and what happened to it, oldest first.
  final List<BoardMessage> thread;

  /// The agent's run so far, step by step.
  final List<WorkStep> steps;

  /// The change as unified-diff lines (`+…`, `-…`, ` …`); empty until there is one.
  final List<String> diff;

  /// Who reviews it before it ships: an agent, a person, or nobody yet.
  final String? reviewer;
  final String? branch;

  /// The most an agent may spend on it, in dollars.
  final double? cap;

  bool get running => run != null && ask == null && !run!.paused;
  bool get paused => run != null && ask == null && run!.paused;
  bool get waiting => ask != null;
  String get pri => 'P$priority';

  /// An agent works it (as opposed to a person, nobody, or the estate).
  bool get byAgent => !const {'Leo', 'unassigned', 'from the estate'}.contains(assignee);

  WorkIssue copyWith({
    String? epic,
    String? project,
    String? title,
    WorkKind? kind,
    int? priority,
    WorkStatus? status,
    String? assignee,
    String? age,
    WorkRun? run,
    bool clearRun = false,
    WorkAsk? ask,
    bool clearAsk = false,
    double? cost,
    bool clearSuggest = false,
    String? description,
    List<WorkLink>? links,
    List<BoardMessage>? thread,
    String? reviewer,
    bool clearReviewer = false,
    String? branch,
  }) =>
      WorkIssue(
        id: id,
        epic: epic ?? this.epic,
        project: project ?? this.project,
        title: title ?? this.title,
        kind: kind ?? this.kind,
        priority: priority ?? this.priority,
        status: status ?? this.status,
        assignee: assignee ?? this.assignee,
        age: age ?? this.age,
        run: clearRun ? null : run ?? this.run,
        ask: clearAsk ? null : ask ?? this.ask,
        checks: checks,
        added: added,
        deleted: deleted,
        cost: cost ?? this.cost,
        suggest: clearSuggest ? null : suggest,
        description: description ?? this.description,
        links: links ?? this.links,
        thread: thread ?? this.thread,
        steps: steps,
        diff: diff,
        reviewer: clearReviewer ? null : reviewer ?? this.reviewer,
        branch: branch ?? this.branch,
        cap: cap,
      );

  /// The issue with [m] at the end of its thread.
  WorkIssue noted(BoardMessage m) => copyWith(thread: [...thread, m]);

  factory WorkIssue.fromJson(Map<String, dynamic> j) => WorkIssue(
        id: (j['id'] as num?)?.round() ?? 0,
        epic: j['epic']?.toString(),
        project: j['project']?.toString() ?? j['epic']?.toString().split('-').first ?? '',
        title: j['title']?.toString() ?? '',
        kind: WorkKind.parse(j['kind']),
        priority: (j['priority'] as num?)?.round() ?? int.tryParse(j['pri']?.toString().replaceFirst('P', '') ?? '') ?? 2,
        status: WorkStatus.parse(j['status']),
        assignee: j['assignee']?.toString() ?? 'unassigned',
        age: j['age']?.toString() ?? '',
        run: WorkRun.fromJson(j['run']),
        ask: WorkAsk.fromJson(j['ask']),
        checks: [for (final c in j['checks'] as List? ?? const []) c.toString()],
        added: (j['added'] as num?)?.round(),
        deleted: (j['deleted'] as num?)?.round(),
        cost: (j['cost'] as num?)?.toDouble(),
        suggest: j['suggest']?.toString(),
        description: j['description']?.toString() ?? '',
        links: [for (final l in j['links'] as List? ?? const []) ?WorkLink.fromJson(l)],
        thread: [for (final m in j['thread'] as List? ?? const []) if (m is Map) BoardMessage.fromJson(m.cast<String, dynamic>())],
        steps: [for (final s in j['steps'] as List? ?? const []) if (s is Map) WorkStep.fromJson(s.cast<String, dynamic>())],
        diff: [for (final d in j['diff'] as List? ?? const []) d.toString()],
        reviewer: j['reviewer']?.toString(),
        branch: j['branch']?.toString(),
        cap: (j['cap'] as num?)?.toDouble(),
      );
}

/// A small card under a board message: what was done, to what, and where.
class BoardCard {
  const BoardCard(this.label, this.title, this.meta);
  final String label;
  final String title;
  final String meta;
}

/// One turn in a board thread, or a comment on an issue. `who` is you, board, an agent's name, or
/// (from the service) the writer's email; `at` is when, ISO 8601, when it is known.
class BoardMessage {
  const BoardMessage(this.who, this.text, {this.card, this.at});
  final String who;
  final String text;
  final BoardCard? card;
  final String? at;

  bool get mine => who == 'you';

  factory BoardMessage.fromJson(Map<String, dynamic> j) {
    final Object? c = j['card'];
    return BoardMessage(
      j['who']?.toString() ?? 'board',
      j['text']?.toString() ?? '',
      at: j['at']?.toString(),
      card: c is Map ? BoardCard(c['label']?.toString() ?? '', c['title']?.toString() ?? '', c['meta']?.toString() ?? '') : null,
    );
  }
}

/// How far each status has come in an epic or a project.
class WorkCounts {
  const WorkCounts({this.backlog = 0, this.todo = 0, this.doing = 0, this.review = 0, this.done = 0});
  final int backlog, todo, doing, review, done;

  int get total => backlog + todo + doing + review + done;
  int get open => total - done;

  WorkCounts operator +(WorkCounts o) => WorkCounts(backlog: backlog + o.backlog, todo: todo + o.todo, doing: doing + o.doing, review: review + o.review, done: done + o.done);
}

/// The whole board.
class WorkBoard {
  const WorkBoard({
    required this.projects,
    required this.epics,
    required this.issues,
    required this.teams,
    required this.nextId,
    this.sample = false,
    this.people = const ['Leo'],
    this.agents = const ['estate-ops'],
  });

  final List<WorkProject> projects;
  final List<WorkEpic> epics;
  final List<WorkIssue> issues;
  final List<WorkTeam> teams;

  /// Who can take an issue: the people first (the first is you), then the agents.
  final List<String> people;
  final List<String> agents;

  /// The person the board calls "me".
  String get me => people.isEmpty ? 'Leo' : people.first;

  /// The id the next issue takes: one sequence for the whole board.
  final int nextId;

  /// The boards' own sample, not a service's answer.
  final bool sample;

  static const String contract = 'QuantlayWorkV1';

  /// A service's board; null when the answer is not the contract.
  static WorkBoard? fromJson(Object? j) {
    if (j is! Map || j['object'] != contract) return null;
    List<Map<String, dynamic>> list(String k) => [for (final x in j[k] as List? ?? const []) if (x is Map) x.cast<String, dynamic>()];
    final List<WorkIssue> issues = [for (final i in list('issues')) WorkIssue.fromJson(i)];
    return WorkBoard(
      projects: [for (final p in list('projects')) WorkProject.fromJson(p)],
      epics: [for (final e in list('epics')) WorkEpic.fromJson(e)],
      issues: issues,
      teams: [for (final t in list('teams')) WorkTeam.fromJson(t)],
      nextId: (j['nextId'] as num?)?.round() ?? (issues.fold<int>(0, (m, i) => i.id > m ? i.id : m) + 1),
      people: [for (final p in j['people'] as List? ?? const ['Leo']) p.toString()],
      agents: [for (final a in j['agents'] as List? ?? const ['estate-ops']) a.toString()],
    );
  }

  WorkBoard copyWith({List<WorkProject>? projects, List<WorkEpic>? epics, List<WorkIssue>? issues, int? nextId}) => WorkBoard(
        projects: projects ?? this.projects,
        epics: epics ?? this.epics,
        issues: issues ?? this.issues,
        teams: teams,
        nextId: nextId ?? this.nextId,
        sample: sample,
        people: people,
        agents: agents,
      );

  // ---- lookups ----

  WorkProject? project(String key) => projects.where((p) => p.key == key).firstOrNull;
  WorkEpic? epic(String? key) => key == null ? null : epics.where((e) => e.key == key).firstOrNull;
  WorkIssue? issue(int id) => issues.where((i) => i.id == id).firstOrNull;
  WorkTeam team(String key) => teams.where((t) => t.key == key).firstOrNull ?? WorkTeam(key, key, '#6e6a63');

  List<WorkEpic> epicsOf(String project) => [for (final e in epics) if (e.project == project) e];
  List<WorkIssue> issuesOf(String epic) => [for (final i in issues) if (i.epic == epic) i];
  List<WorkIssue> get inbox => [for (final i in issues) if (i.status == WorkStatus.inbox) i];
  List<WorkIssue> get asks => [for (final i in issues) if (i.waiting) i];
  List<WorkIssue> get running => [for (final i in issues) if (i.running) i];

  /// The teams a project's epics belong to, in the order they first appear.
  List<WorkTeam> teamsOf(String project) => [for (final k in {for (final e in epicsOf(project)) e.team}) team(k)];

  // ---- counts ----

  WorkCounts countsOf(WorkEpic e) {
    int b = 0, t = 0, d = 0, r = 0, done = e.baseDone;
    for (final i in issuesOf(e.key)) {
      switch (i.status) {
        case WorkStatus.backlog:
          b++;
        case WorkStatus.todo:
          t++;
        case WorkStatus.doing:
          d++;
        case WorkStatus.review:
          r++;
        case WorkStatus.done:
          done++;
        case WorkStatus.inbox:
          break;
      }
    }
    return WorkCounts(backlog: b, todo: t, doing: d, review: r, done: done);
  }

  WorkCounts countsOfProject(String project) => epicsOf(project).fold(const WorkCounts(), (a, e) => a + countsOf(e));

  double get costToday => issues.fold(0, (a, i) => a + (i.cost ?? 0));

  // ---- the reducer ----

  /// The board after [intent], and what to say about it. An intent that cannot apply leaves
  /// the board as it was and says why.
  /// [at] stamps what it writes into a thread (ISO 8601); the service stamps its own.
  WorkOutcome apply(WorkIntent intent, {String? at}) {
    final WorkOutcome o = _apply(intent, at).copy(intent: intent);
    // what an intent did to an issue is noted in that issue's thread, so its page keeps the history
    final int? id = intent.issueId;
    final WorkIssue? after = id == null ? null : o.board.issue(id);
    final String? note = o.note;
    if (after == null || note == null || identical(o.board, this)) return o;
    return o.copy(board: o.board._replace(after.noted(BoardMessage('board', note, card: o.card, at: at))));
  }

  WorkOutcome _apply(WorkIntent intent, String? at) {
    return switch (intent) {
      AddProject(:final name) => _addProject(name),
      AddEpic(:final project, :final title, :final team, :final target) => _addEpic(project, title, team, target),
      AddIssue() => _addIssue(intent, at),
      MoveIssue(:final id, :final to) => _move(id, to),
      AssignIssue(:final id, :final who) => _assign(id, who),
      AnswerAsk(:final id, :final option) => _answer(id, option),
      FileIssue(:final id, :final epic) => _file(id, epic),
      EditIssue() => _edit(intent),
      CommentIssue(:final id, :final text, :final who) => _comment(id, text, who, at),
      LinkIssue(:final id, :final url, :final label) => _link(id, url, label),
      UnlinkIssue(:final id, :final url) => _unlink(id, url),
      PauseRun(:final id, :final pause) => _pause(id, pause),
      TakeOver(:final id) => _takeOver(id),
    };
  }

  WorkOutcome _addProject(String name) {
    final List<String> words = name.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    String key = words.take(2).map((w) => w[0]).join().toUpperCase();
    if (key.length < 2) key = (key + (words.isNotEmpty && words.first.length > 1 ? words.first[1] : 'P')).toUpperCase();
    if (key.isEmpty) key = 'NP';
    final Set<String> taken = {for (final p in projects) p.key};
    for (int c = 0; taken.contains(key) && c < 26; c++) {
      key = '${key[0]}${String.fromCharCode(65 + c)}';
    }
    final WorkProject p = WorkProject(key: key, name: name, color: '#6e5b8a', health: 'New');
    return WorkOutcome(copyWith(projects: [...projects, p]), 'Made the project. Give it an epic next.',
        card: BoardCard('ADDED · PROJECT $key', name, 'no epics yet'), openProject: key);
  }

  WorkOutcome _addEpic(String projectKey, String title, String team, String target) {
    final WorkProject? p = project(projectKey);
    if (p == null) return WorkOutcome(this, 'Which project? Try: add epic “Founding supporters” to Quantlay for product');
    final Set<String> taken = {for (final e in epics) e.key};
    int n = epicsOf(p.key).length + 1;
    while (taken.contains('${p.key}-E$n')) {
      n++;
    }
    final WorkEpic e = WorkEpic(key: '${p.key}-E$n', project: p.key, title: title, team: team, target: target);
    return WorkOutcome(copyWith(epics: [...epics, e]), 'Added it to ${p.name}.',
        card: BoardCard('ADDED · EPIC ${e.key}', title, '${p.name} · ${this.team(team).label}${target == '—' ? '' : ' · by $target'}'), expand: e.key);
  }

  WorkOutcome _addIssue(AddIssue a, String? at) {
    final WorkEpic? e = epic(a.epic);
    // no epic but a project: it lands in the project's inbox for triage to sort
    final WorkProject? inboxOf = e == null && a.epic == null ? project(a.project ?? '') : null;
    if (e == null && inboxOf == null) return WorkOutcome(this, 'Which epic? Use its key — try: add issue “Retry on 429” to QL-E1 p1');
    final WorkStatus status = inboxOf != null ? WorkStatus.inbox : (a.status == WorkStatus.inbox ? WorkStatus.todo : a.status);
    final String who = _who(a.assignee);
    WorkIssue i = WorkIssue(
      id: nextId,
      epic: e?.key,
      project: e?.project ?? inboxOf!.key,
      title: a.title,
      kind: a.kind,
      priority: a.priority,
      status: status,
      assignee: inboxOf != null && who == 'unassigned' ? 'unassigned' : who,
      age: 'now',
      description: a.description,
      links: [for (final u in a.links) WorkLink(u)],
      thread: [BoardMessage('board', 'Filed${e == null ? ' in the ${inboxOf!.name} inbox' : ' under ${e.key}'}.', at: at)],
    );
    // on the sample, the builder starts on what it is given; a stored board waits for an agent's own run
    if (sample && who == 'builder' && e != null && status != WorkStatus.review && status != WorkStatus.done) {
      i = i.copyWith(status: WorkStatus.doing, run: WorkRun('Read', 'planning #${i.id}'), cost: 0);
    }
    final String where = e == null ? '${inboxOf!.key} inbox' : e.key;
    final String sits = switch (i.status) {
      WorkStatus.inbox => 'It waits in the inbox until it is filed.',
      WorkStatus.doing when i.run != null => 'The builder has started on it.',
      WorkStatus.doing => 'It is in progress.',
      WorkStatus.backlog => 'It sits in the backlog.',
      _ => 'It sits in ${i.status.label[0]}${i.status.label.substring(1).toLowerCase()} until you or the builder pick it up.',
    };
    return WorkOutcome(copyWith(issues: [...issues, i], nextId: nextId + 1), 'Filed #${i.id}. $sits',
        card: BoardCard('ADDED · #${i.id} · ${i.pri}', a.title, e == null ? where : '${e.key} · ${e.title}'), expand: e?.key, issue: i.id);
  }

  /// "me" and your name are you; anyone else as they are named; nobody is unassigned.
  String _who(String who) {
    final String w = who.trim();
    if (w.isEmpty || w.toLowerCase() == 'unassigned' || w.toLowerCase() == 'nobody') return 'unassigned';
    if (w.toLowerCase() == 'me' || w.toLowerCase() == me.toLowerCase()) return me;
    return people.where((p) => p.toLowerCase() == w.toLowerCase()).firstOrNull ?? w.toLowerCase();
  }

  WorkOutcome _move(int id, WorkStatus to) {
    final WorkIssue? i = issue(id);
    if (i == null) return WorkOutcome(this, 'No issue #$id on the board.');
    if (i.status == WorkStatus.inbox) return WorkOutcome(this, '#$id is still in the inbox. File it under an epic first.');
    if (to == WorkStatus.inbox) return WorkOutcome(this, 'Move it where? backlog, todo, in progress, review or done.');
    final String where = to == WorkStatus.doing ? 'in progress' : to.name;
    final BoardCard card = BoardCard('MOVED · ${to.label}', i.title, i.epic ?? i.project);
    // a finished issue stays on the board as done: its epic counts it, its page keeps its thread
    final WorkIssue moved = to == WorkStatus.doing ? i.copyWith(status: to) : i.copyWith(status: to, clearRun: true, clearAsk: true);
    return WorkOutcome(_replace(moved), 'Moved #$id to $where.', card: card, note: 'Moved to $where.');
  }

  WorkOutcome _assign(int id, String who) {
    final WorkIssue? i = issue(id);
    if (i == null) return WorkOutcome(this, 'No issue #$id on the board.');
    final String name = _who(who);
    WorkIssue next = i.copyWith(assignee: name);
    // on the sample, the builder starts on what it is given, unless it is still unsorted or already in review
    if (sample && name == 'builder' && i.epic != null && i.status != WorkStatus.review && i.status != WorkStatus.done) {
      next = next.copyWith(status: WorkStatus.doing, run: WorkRun('Read', 'planning #$id'), cost: i.cost ?? 0);
    } else if (name != i.assignee && i.run != null && !agents.contains(name)) {
      // a person or nobody holds it now: the agent's run stops where it was
      next = next.copyWith(clearRun: true);
    }
    final String said = name == 'unassigned' ? '#$id is unassigned.' : '#$id is with $name.';
    return WorkOutcome(_replace(next), said, card: BoardCard('ASSIGNED', i.title, name), note: name == 'unassigned' ? 'Unassigned.' : 'Assigned to $name.');
  }

  WorkOutcome _answer(int id, int option) {
    final WorkIssue? i = issue(id);
    final WorkAsk? ask = i?.ask;
    if (i == null || ask == null || option < 0 || option >= ask.options.length) return WorkOutcome(this, 'I couldn’t match that to a waiting question.');
    final String choice = ask.options[option];
    // on the sample the agent goes on at once; a stored board's agent reports its own run
    return WorkOutcome(_replace(sample ? i.copyWith(clearAsk: true, run: WorkRun('Plan', choice.toLowerCase())) : i.copyWith(clearAsk: true)),
        sample ? '${i.assignee} picks it up with “$choice”. I’ll ping you when #$id reaches review.' : '${i.assignee} has the answer: “$choice”.',
        echo: '#$id: $choice', note: 'You answered “${ask.question}”: $choice.');
  }

  WorkOutcome _file(int id, String? epicKey) {
    final WorkIssue? i = issue(id);
    if (i == null || i.status != WorkStatus.inbox) return WorkOutcome(this, 'No #$id in the inbox.');
    final WorkEpic? e = epic(epicKey ?? i.suggest);
    if (e == null) return WorkOutcome(this, 'File #$id where? Name an epic.');
    final WorkIssue filed = i.copyWith(epic: e.key, status: WorkStatus.todo, kind: i.kind == WorkKind.alert ? WorkKind.fix : i.kind, clearSuggest: true);
    return WorkOutcome(_replace(filed), 'Filed #$id under ${e.key}.', card: BoardCard('FILED · TODO', i.title, e.title), note: 'Filed under ${e.key}.');
  }

  WorkOutcome _edit(EditIssue x) {
    final WorkIssue? i = issue(x.id);
    if (i == null) return WorkOutcome(this, 'No issue #${x.id} on the board.');
    final WorkEpic? e = x.epic == null ? null : epic(x.epic);
    if (x.epic != null && e == null) return WorkOutcome(this, 'No epic ${x.epic}.');
    final String? title = x.title?.trim();
    if (title != null && title.isEmpty) return WorkOutcome(this, 'An issue needs a title.');
    final List<String> changed = [
      if (title != null && title != i.title) 'title',
      if (x.description != null && x.description != i.description) 'description',
      if (x.kind != null && x.kind != i.kind) 'kind → ${x.kind!.label}',
      if (x.priority != null && x.priority != i.priority) 'priority → P${x.priority}',
      if (e != null && e.key != i.epic) 'epic → ${e.key}',
      if (x.reviewer != null && x.reviewer != (i.reviewer ?? '')) x.reviewer!.isEmpty ? 'no reviewer' : 'reviewer → ${_who(x.reviewer!)}',
      if (x.branch != null && x.branch != (i.branch ?? '')) 'branch → ${x.branch}',
    ];
    if (changed.isEmpty) return WorkOutcome(this, 'Nothing changed on #${x.id}.');
    final WorkIssue next = i.copyWith(
      title: title,
      description: x.description,
      kind: x.kind,
      priority: x.priority,
      // filing an inbox item under an epic sorts it
      epic: e?.key,
      project: e?.project,
      status: e != null && i.status == WorkStatus.inbox ? WorkStatus.todo : null,
      clearSuggest: e != null,
      reviewer: x.reviewer == null || x.reviewer!.isEmpty ? null : _who(x.reviewer!),
      clearReviewer: x.reviewer != null && x.reviewer!.isEmpty,
      branch: x.branch,
    );
    final String words = '${changed.first[0].toUpperCase()}${changed.join(', ').substring(1)}';
    return WorkOutcome(_replace(next), 'Changed #${x.id}: ${changed.join(', ')}.', note: '$words.', expand: e?.key);
  }

  WorkOutcome _comment(int id, String text, String who, String? at) {
    final WorkIssue? i = issue(id);
    final String t = text.trim();
    if (i == null) return WorkOutcome(this, 'No issue #$id on the board.');
    if (t.isEmpty) return WorkOutcome(this, 'Say something first.');
    return WorkOutcome(_replace(i.noted(BoardMessage(who, t, at: at))), 'Commented on #$id.');
  }

  WorkOutcome _link(int id, String url, String? label) {
    final WorkIssue? i = issue(id);
    if (i == null) return WorkOutcome(this, 'No issue #$id on the board.');
    final String u = url.trim();
    final Uri? parsed = Uri.tryParse(u);
    if (parsed == null || !parsed.hasScheme || !(parsed.isScheme('http') || parsed.isScheme('https')) || parsed.host.isEmpty) {
      return WorkOutcome(this, 'That is not a web address: $u');
    }
    if (i.links.any((l) => l.url == u)) return WorkOutcome(this, '#$id already links it.');
    final WorkLink l = WorkLink(u, label: label == null || label.trim().isEmpty ? null : label.trim());
    return WorkOutcome(_replace(i.copyWith(links: [...i.links, l])), 'Linked ${l.kind.label.toLowerCase()} ${l.title} to #$id.', note: 'Linked ${l.kind.label.toLowerCase()} ${l.title}.');
  }

  WorkOutcome _unlink(int id, String url) {
    final WorkIssue? i = issue(id);
    final WorkLink? l = i?.links.where((x) => x.url == url).firstOrNull;
    if (i == null || l == null) return WorkOutcome(this, 'No such link on #$id.');
    return WorkOutcome(_replace(i.copyWith(links: [for (final x in i.links) if (x.url != url) x])), 'Removed ${l.title} from #$id.', note: 'Removed the link ${l.title}.');
  }

  WorkOutcome _pause(int id, bool pause) {
    final WorkIssue? i = issue(id);
    final WorkRun? r = i?.run;
    if (i == null || r == null) return WorkOutcome(this, 'Nothing is running on #$id.');
    if (r.paused == pause) return WorkOutcome(this, pause ? '#$id is already paused.' : '#$id is already running.');
    return WorkOutcome(_replace(i.copyWith(run: WorkRun(r.tool, r.file, paused: pause))), pause ? 'Paused #$id. Nothing half-written will land.' : 'Resumed #$id.',
        note: pause ? 'Paused the run. Nothing half-written will land.' : 'Resumed the run.');
  }

  WorkOutcome _takeOver(int id) {
    final WorkIssue? i = issue(id);
    if (i == null) return WorkOutcome(this, 'No issue #$id on the board.');
    if (i.assignee == me) return WorkOutcome(this, '#$id is already yours.');
    final String from = i.assignee;
    final WorkIssue next = i.copyWith(assignee: me, clearRun: true, clearAsk: true, status: i.status == WorkStatus.backlog || i.status == WorkStatus.todo ? WorkStatus.doing : null);
    return WorkOutcome(_replace(next), '#$id is yours now.',
        card: BoardCard('HANDED OVER', '#$id · ${i.title}', '$from → $me'), note: '$me took it over${from == 'unassigned' ? '' : ' from $from'}${i.branch == null ? '' : '; ${i.branch} has everything so far'}.');
  }

  WorkBoard _replace(WorkIssue next) => copyWith(issues: [for (final x in issues) x.id == next.id ? next : x]);
}

/// A change to the board, whoever asks for it. [toJson] is what the console sends the ops
/// service (`POST /work/intents`), which applies the same change to the stored board.
sealed class WorkIntent {
  const WorkIntent();

  /// The issue it changes, when it changes one.
  int? get issueId => null;

  Map<String, dynamic> toJson();
}

class AddProject extends WorkIntent {
  const AddProject(this.name);
  final String name;

  @override
  Map<String, dynamic> toJson() => {'intent': 'add_project', 'name': name};
}

class AddEpic extends WorkIntent {
  const AddEpic(this.project, this.title, {this.team = 'product', this.target = '—'});
  final String project;
  final String title;
  final String team;
  final String target;

  @override
  Map<String, dynamic> toJson() => {'intent': 'add_epic', 'project': project, 'title': title, 'team': team, 'target': target};
}

/// A new issue under [epic]; with no epic, into [project]'s inbox.
class AddIssue extends WorkIntent {
  const AddIssue(
    this.epic,
    this.title, {
    this.kind = WorkKind.feat,
    this.priority = 2,
    this.project,
    this.description = '',
    this.assignee = 'unassigned',
    this.status = WorkStatus.todo,
    this.links = const [],
  });
  final String? epic;
  final String title;
  final WorkKind kind;
  final int priority;
  final String? project;
  final String description;
  final String assignee;

  /// Backlog or Todo (or in progress, review); an issue with no epic goes to the inbox.
  final WorkStatus status;
  final List<String> links;

  @override
  Map<String, dynamic> toJson() => {
        'intent': 'add_issue',
        'epic': ?epic,
        'project': ?project,
        'title': title,
        'kind': kind.name,
        'priority': priority,
        'description': description,
        'assignee': assignee,
        'status': status.name,
        'links': links,
      };
}

class MoveIssue extends WorkIntent {
  const MoveIssue(this.id, this.to);
  final int id;
  final WorkStatus to;

  @override
  int get issueId => id;

  @override
  Map<String, dynamic> toJson() => {'intent': 'move_issue', 'id': id, 'to': to.name};
}

class AssignIssue extends WorkIntent {
  const AssignIssue(this.id, this.who);
  final int id;
  final String who;

  @override
  int get issueId => id;

  @override
  Map<String, dynamic> toJson() => {'intent': 'assign_issue', 'id': id, 'who': who};
}

class AnswerAsk extends WorkIntent {
  const AnswerAsk(this.id, this.option);
  final int id;
  final int option;

  @override
  int get issueId => id;

  @override
  Map<String, dynamic> toJson() => {'intent': 'answer_ask', 'id': id, 'option': option};
}

class FileIssue extends WorkIntent {
  const FileIssue(this.id, [this.epic]);
  final int id;
  final String? epic;

  @override
  int get issueId => id;

  @override
  Map<String, dynamic> toJson() => {'intent': 'file_issue', 'id': id, 'epic': ?epic};
}

/// Change what an issue says or where it sits; a null field stays as it is. An empty reviewer
/// clears it.
class EditIssue extends WorkIntent {
  const EditIssue(this.id, {this.title, this.description, this.kind, this.priority, this.epic, this.reviewer, this.branch});
  final int id;
  final String? title;
  final String? description;
  final WorkKind? kind;
  final int? priority;
  final String? epic;
  final String? reviewer;
  final String? branch;

  @override
  int get issueId => id;

  @override
  Map<String, dynamic> toJson() => {
        'intent': 'edit_issue',
        'id': id,
        'title': ?title,
        'description': ?description,
        'kind': ?kind?.name,
        'priority': ?priority,
        'epic': ?epic,
        'reviewer': ?reviewer,
        'branch': ?branch,
      };
}

/// A comment on an issue. The service signs it with the writer; here it is yours.
class CommentIssue extends WorkIntent {
  const CommentIssue(this.id, this.text, {this.who = 'you'});
  final int id;
  final String text;
  final String who;

  // a comment is its own record in the thread, not a note about it
  @override
  int? get issueId => null;

  @override
  Map<String, dynamic> toJson() => {'intent': 'comment_issue', 'id': id, 'text': text};
}

class LinkIssue extends WorkIntent {
  const LinkIssue(this.id, this.url, {this.label});
  final int id;
  final String url;
  final String? label;

  @override
  int get issueId => id;

  @override
  Map<String, dynamic> toJson() => {'intent': 'link_issue', 'id': id, 'url': url, 'label': ?label};
}

class UnlinkIssue extends WorkIntent {
  const UnlinkIssue(this.id, this.url);
  final int id;
  final String url;

  @override
  int get issueId => id;

  @override
  Map<String, dynamic> toJson() => {'intent': 'unlink_issue', 'id': id, 'url': url};
}

/// Pause the agent's run on an issue where it stands, or let it go on.
class PauseRun extends WorkIntent {
  const PauseRun(this.id, {this.pause = true});
  final int id;
  final bool pause;

  @override
  int get issueId => id;

  @override
  Map<String, dynamic> toJson() => {'intent': 'pause_run', 'id': id, 'pause': pause};
}

/// Take an issue from whoever holds it: it is yours, the agent's run stops.
class TakeOver extends WorkIntent {
  const TakeOver(this.id);
  final int id;

  @override
  int get issueId => id;

  @override
  Map<String, dynamic> toJson() => {'intent': 'take_over', 'id': id};
}

/// The board after an intent or a question, what the board says, and where the page should go:
/// a project or epic to set the Board view to (and turn to it), an epic row to open, a team to filter to, or the
/// whole portfolio. `echo` replaces the words you typed in the thread (an answer reads "#49: Next
/// kickoff" however it was typed).
class WorkOutcome {
  const WorkOutcome(this.board, this.reply,
      {this.card, this.openProject, this.openEpic, this.showBoard = false, this.expand, this.team, this.portfolio = false, this.echo, this.note, this.issue, this.openIssue = false, this.intent});
  final WorkBoard board;
  final String reply;
  final BoardCard? card;

  /// The change that made it, when one did (a question changes nothing).
  final WorkIntent? intent;

  /// What the change says in the issue's own thread.
  final String? note;

  /// The issue it made or named; with [openIssue] the page turns to it.
  final int? issue;
  final bool openIssue;

  WorkOutcome copy({WorkBoard? board, WorkIntent? intent}) => WorkOutcome(board ?? this.board, reply,
      card: card,
      openProject: openProject,
      openEpic: openEpic,
      showBoard: showBoard,
      expand: expand,
      team: team,
      portfolio: portfolio,
      echo: echo,
      note: note,
      issue: issue,
      openIssue: openIssue,
      intent: intent ?? this.intent);

  /// The project (and epic) the Board view is set to; with [showBoard] the page turns to it.
  final String? openProject;
  final String? openEpic;
  final bool showBoard;
  final String? expand;
  final String? team;
  final bool portfolio;
  final String? echo;
}
