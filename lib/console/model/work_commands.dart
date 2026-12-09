import 'work.dart';

/// "Tell the board": what the overview's chat understands, as one pure function from the board
/// and your words to the board after them and the board's reply (board 12's grammar). [at]
/// stamps what it writes into an issue's thread.
///
/// A link (`link https://… to #41`) or a comment (`comment on #41: …`) is read first, whole.
/// Then the trailing modifiers come off: a priority (`p1`), a team (`for ml`), a target
/// (`by Nov 20`). Then the first matching command wins: add a project, an epic or an issue; move
/// or assign an issue; answer a question (`#49: next kickoff`, or `#49: 1`); what waits on you;
/// show something; the status of a project; else what it can do. An answer is read before "what
/// waits", so an answer that happens to say "needs" still lands as an answer.
WorkOutcome boardTurn(WorkBoard board, String text, {String? at}) {
  // a link or a comment is read whole, before any modifier comes off its words
  // ---- link a page to an issue, comment on one ----
  final RegExpMatch? link = RegExp(r'^(?:link|attach)\s+(https?://\S+)\s+(?:to|on)\s+#?(\d+)\s*$', caseSensitive: false).firstMatch(text.trim());
  if (link != null) return board.apply(LinkIssue(int.parse(link.group(2)!), link.group(1)!), at: at);
  final RegExpMatch? comment = RegExp(r'^(?:comment|note)\s+(?:on\s+)?#?(\d+)\s*[:,—-]?\s+(.+)$', caseSensitive: false, dotAll: true).firstMatch(text.trim());
  if (comment != null) return board.apply(CommentIssue(int.parse(comment.group(1)!), comment.group(2)!.trim()), at: at);

  String rest = text.trim();
  int priority = 2;
  String? team;
  String? target;
  final RegExpMatch? p = RegExp(r'\s+p([0-3])\b', caseSensitive: false).firstMatch(rest);
  if (p != null) {
    priority = int.parse(p.group(1)!);
    rest = rest.replaceRange(p.start, p.end, '');
  }
  final RegExpMatch? t = RegExp(r'\s+for (product|ml|web|platform|ops(?: crew)?)\b', caseSensitive: false).firstMatch(rest);
  if (t != null) {
    team = t.group(1)!.toLowerCase().startsWith('ops') ? 'ops' : t.group(1)!.toLowerCase();
    rest = rest.replaceRange(t.start, t.end, '');
  }
  final RegExpMatch? by = RegExp(r'\s+by ([a-z]{3})[a-z]*\.? (\d{1,2})\b', caseSensitive: false).firstMatch(rest);
  if (by != null) {
    final String m = by.group(1)!;
    target = '${m[0].toUpperCase()}${m.substring(1).toLowerCase()} ${by.group(2)}';
    rest = rest.replaceRange(by.start, by.end, '');
  }
  rest = rest.trim();
  final String lower = rest.toLowerCase();

  // ---- add a project ----
  final RegExpMatch? addProject = RegExp(r'^(?:add|new|create)\s+(?:a\s+|an\s+)?project\s+(.+)$', caseSensitive: false).firstMatch(rest);
  if (addProject != null) return board.apply(AddProject(_unquote(addProject.group(1)!)), at: at);

  // ---- add an epic to a project ----
  final RegExpMatch? addEpic = RegExp(r'^(?:add|new|create)\s+(?:a\s+|an\s+)?epic\s+(.+)$', caseSensitive: false).firstMatch(rest);
  if (addEpic != null) {
    final (String title, String? where) = _titleAndPlace(addEpic.group(1)!);
    final WorkProject? project = where == null ? null : _projectNamed(board, where);
    if (project == null) return WorkOutcome(board, 'Which project? Try: add epic “Founding supporters” to Quantlay for product');
    return board.apply(AddEpic(project.key, title, team: team ?? 'product', target: target ?? '—'), at: at);
  }

  // ---- add an issue to an epic ----
  final RegExpMatch? addIssue = RegExp(r'^(?:add|new|create|file)\s+(?:a\s+|an\s+)?(issue|task|bug|fix|feat|feature|chore)\s+(.+)$', caseSensitive: false).firstMatch(rest);
  if (addIssue != null) {
    final String word = addIssue.group(1)!.toLowerCase();
    final WorkKind kind = word == 'bug' || word == 'fix' ? WorkKind.fix : word == 'chore' ? WorkKind.chore : WorkKind.feat;
    final (String title, String? where) = _titleAndPlace(addIssue.group(2)!);
    final WorkEpic? epic = where == null ? null : _epicNamed(board, where);
    if (epic == null) return WorkOutcome(board, 'Which epic? Use its key — try: add issue “Retry on 429” to QL-E1 p1');
    return board.apply(AddIssue(epic.key, title, kind: kind, priority: priority), at: at);
  }

  // ---- move an issue ----
  final RegExpMatch? move = RegExp(r'^(?:move|mark|set)\s+#?(\d+)\s+(?:to|as|in|into)\s+(.+)$', caseSensitive: false).firstMatch(rest);
  if (move != null) {
    final int id = int.parse(move.group(1)!);
    final WorkStatus? to = _statusWord(move.group(2)!);
    if (board.issue(id) == null) return WorkOutcome(board, 'No issue #$id on the board.');
    if (to == null) return WorkOutcome(board, 'Move it where? backlog, todo, in progress, review or done.');
    return board.apply(MoveIssue(id, to), at: at);
  }

  // ---- assign an issue ----
  final RegExpMatch? assign = RegExp(r'^assign\s+#?(\d+)\s+to\s+(.+)$', caseSensitive: false).firstMatch(rest);
  if (assign != null) return board.apply(AssignIssue(int.parse(assign.group(1)!), assign.group(2)!.trim()), at: at);

  // ---- answer a question: "#49: next kickoff" or "#49: 1" ----
  final RegExpMatch? answer = RegExp(r'^#?(\d+)\s*:\s*(.+)$').firstMatch(rest);
  if (answer != null) {
    final int id = int.parse(answer.group(1)!);
    final WorkAsk? ask = board.issue(id)?.ask;
    final String said = answer.group(2)!.trim().toLowerCase();
    final int? n = int.tryParse(said);
    final int option = ask == null ? -1 : n != null ? n - 1 : ask.options.indexWhere((o) => o.toLowerCase().startsWith(said));
    return board.apply(AnswerAsk(id, option), at: at);
  }

  // ---- what waits on you ----
  if (RegExp(r'\b(waits?|waiting|blocked|blocking|needs?|asks?)\b').hasMatch(lower)) {
    final List<WorkIssue> asks = board.asks;
    if (asks.isEmpty) return WorkOutcome(board, 'Nothing waits on you.');
    final WorkIssue first = asks.first;
    return WorkOutcome(board, [for (final a in asks) '#${a.id} · ${a.ask!.question}', 'Answer on the Board, or reply “#${first.id}: ${first.ask!.options.first}”.'].join('\n'));
  }

  // ---- show / open / board something ----
  final RegExpMatch? show = RegExp(r'^(?:show|open|board)\s+(?:me\s+)?(?:the\s+)?(.+)$', caseSensitive: false).firstMatch(rest);
  if (show != null) {
    final String what = show.group(1)!.trim();
    final RegExpMatch? number = RegExp(r'^(?:issue\s+)?#(\d+)$', caseSensitive: false).firstMatch(what);
    if (number != null) {
      final int id = int.parse(number.group(1)!);
      return board.issue(id) == null ? WorkOutcome(board, 'No issue #$id on the board.') : WorkOutcome(board, 'Opened #$id.', issue: id, openIssue: true);
    }
    if (RegExp(r'\b(portfolio|everything|all)\b', caseSensitive: false).hasMatch(what)) return WorkOutcome(board, 'The whole portfolio.', portfolio: true, team: 'all');
    // an epic by its key, then a project by key or name, then an epic by its title
    final WorkEpic? byKey = _epicNamed(board, what, keyOnly: true);
    final WorkProject? project = byKey == null ? _projectNamed(board, what) : null;
    final WorkEpic? epic = byKey ?? (project == null ? _epicNamed(board, what) : null);
    if (epic != null) return WorkOutcome(board, 'Opened ${epic.key} as a board.', openProject: epic.project, openEpic: epic.key, showBoard: true);
    if (project != null) return WorkOutcome(board, 'Opened ${project.name} as a board.', openProject: project.key, showBoard: true);
    final WorkTeam? teamNamed = board.teams.where((t) => t.label.toLowerCase() == what.toLowerCase() || t.key == what.toLowerCase()).firstOrNull;
    if (teamNamed != null) return WorkOutcome(board, 'Filtered to ${teamNamed.label}.', team: teamNamed.key);
  }

  // ---- the status of a project ----
  final RegExpMatch? status = RegExp(r'(?:status|how is|how’s|how.s)\s+(?:of\s+)?(.+?)\??$', caseSensitive: false).firstMatch(rest);
  if (status != null) {
    final WorkProject? project = _projectNamed(board, status.group(1)!);
    if (project != null) {
      final WorkCounts c = board.countsOfProject(project.key);
      return WorkOutcome(board,
          '${project.name}: ${project.health.toLowerCase()}. ${board.epicsOf(project.key).length} epics, ${c.open} open, ${c.done} done; ${c.doing} in progress, ${c.review} in review.');
    }
  }

  return WorkOutcome(board,
      'I can add, move, assign and show. For example:\nadd epic “Founding supporters” to Quantlay for product by Nov 20\nadd bug “Retry on 429” to QL-E1 p1\nmove #48 to done · assign #46 to builder\nshow SB-E1 · open #41 · what waits on me?\nlink https://… to #41 · comment on #41: …');
}

/// A title in quotes (“…”, "…", '…') or bare, and the place after its last `to`/`in`/`under`/`into`.
(String, String?) _titleAndPlace(String s) {
  final RegExpMatch? quoted = RegExp(r'''^[“"'‘](.+?)[”"'’]\s*(?:(?:to|in|under|into)\s+(.+))?$''', caseSensitive: false).firstMatch(s.trim());
  if (quoted != null) return (quoted.group(1)!.trim(), quoted.group(2)?.trim());
  final RegExpMatch? bare = RegExp(r'^(.+)\s+(?:to|in|under|into)\s+(.+)$', caseSensitive: false).firstMatch(s.trim());
  if (bare != null) return (bare.group(1)!.trim(), bare.group(2)!.trim());
  return (s.trim(), null);
}

String _unquote(String s) => s.trim().replaceAll(RegExp(r'''^[“"'‘]|[”"'’]$'''), '').trim();

/// A project by its key or a piece of its name.
WorkProject? _projectNamed(WorkBoard board, String words) {
  final String w = words.trim().toLowerCase().replaceAll(RegExp(r'[?.!]+$'), '');
  if (w.isEmpty) return null;
  return board.projects.where((p) => p.key.toLowerCase() == w).firstOrNull ??
      board.projects.where((p) => p.name.toLowerCase().contains(w) || w.contains(p.name.toLowerCase())).firstOrNull;
}

/// An epic by its key or (unless [keyOnly]) a piece of its title.
WorkEpic? _epicNamed(WorkBoard board, String words, {bool keyOnly = false}) {
  final String w = words.trim().toLowerCase().replaceAll(RegExp(r'[?.!]+$'), '');
  if (w.isEmpty) return null;
  final WorkEpic? byKey = board.epics.where((e) => e.key.toLowerCase() == w).firstOrNull;
  if (byKey != null || keyOnly || w.length < 4) return byKey;
  return board.epics.where((e) => e.title.toLowerCase().contains(w)).firstOrNull;
}

WorkStatus? _statusWord(String words) => switch (words.trim().toLowerCase().replaceAll(RegExp(r'[?.!]+$'), '')) {
      'backlog' => WorkStatus.backlog,
      'todo' || 'to do' || 'next' => WorkStatus.todo,
      'doing' || 'progress' || 'in progress' || 'start' || 'started' => WorkStatus.doing,
      'review' => WorkStatus.review,
      'done' || 'closed' || 'shipped' || 'ship' => WorkStatus.done,
      _ => null,
    };
