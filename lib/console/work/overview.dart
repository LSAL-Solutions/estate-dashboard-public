import 'package:material_ui/material_ui.dart';

import '../../theme/estate_theme.dart';
import '../console_state.dart';
import '../live/palette.dart';
import '../model/work.dart';
import 'new_work.dart';
import 'work_palette.dart';
import 'work_widgets.dart';

/// The team filter both views share: a TEAM label, then All teams and one chip per team.
class TeamFilter extends StatelessWidget {
  const TeamFilter({super.key});

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        const Overline('Team'),
        WorkFilterChip(label: 'All teams', on: state.workTeam == 'all', onTap: () => state.setWorkTeam('all')),
        for (final t in state.work.teams) WorkFilterChip(label: t.label, dot: WorkPalette.hex(t.color), on: state.workTeam == t.key, onTap: () => state.setWorkTeam(t.key)),
      ],
    );
  }
}

// ---- the portfolio ----

/// Board 12's portfolio: a card per project, its epics as rows that open into four lanes.
class Portfolio extends StatelessWidget {
  const Portfolio({super.key});

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final WorkBoard b = state.work;
    // a project shows while one of its epics fits the filter; one with no epics always shows
    final List<WorkProject> shown = [
      for (final p in b.projects)
        if (state.workTeam == 'all' || b.epicsOf(p.key).isEmpty || b.epicsOf(p.key).any((e) => e.team == state.workTeam)) p,
    ];
    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 32),
      itemCount: shown.length,
      separatorBuilder: (_, _) => const SizedBox(height: 16),
      itemBuilder: (context, i) => _ProjectCard(project: shown[i]),
    );
  }
}

class _ProjectCard extends StatelessWidget {
  const _ProjectCard({required this.project});
  final WorkProject project;

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final WorkBoard b = state.work;
    final List<WorkEpic> epics = [for (final e in b.epicsOf(project.key)) if (state.workTeam == 'all' || e.team == state.workTeam) e];
    // the card counts what the filter shows, as its rows do
    final WorkCounts counts = epics.fold(const WorkCounts(), (a, e) => a + b.countsOf(e));
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
      decoration: BoxDecoration(color: LivePalette.white, borderRadius: BorderRadius.circular(EstateShape.card), border: Border.all(color: LivePalette.hair)),
      child: LayoutBuilder(builder: (context, c) {
        final bool narrow = c.maxWidth < 620;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                spacing: 14,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: WorkPalette.hex(project.color), borderRadius: BorderRadius.circular(EstateShape.card)),
                    child: Text(project.key, style: workMono(13, color: LivePalette.white, weight: FontWeight.w500)),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 4,
                      children: [
                        Wrap(
                          spacing: 10,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [Text(project.name, style: workSerif(22, height: 1.27)), HealthChip(project.health)],
                        ),
                        Wrap(
                          spacing: 12,
                          children: [
                            for (final t in b.teamsOf(project.key))
                              Row(mainAxisSize: MainAxisSize.min, spacing: 5, children: [Dot(WorkPalette.hex(t.color), size: 7), Text(t.label, style: workSans(12, color: LivePalette.muted))]),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (!narrow) ...[
                    Text('${counts.open} open · ${counts.done} done', style: workMono(12, color: LivePalette.inkSoft)),
                    StackedBar(counts, width: 160),
                  ],
                  IconButton(
                    tooltip: 'New epic in ${project.name}',
                    onPressed: () => showNewWork(context, state, kind: NewWorkKind.epic, project: project.key),
                    icon: const Icon(Icons.add, size: 20),
                  ),
                  PillButton(label: 'Board', tooltip: 'Open ${project.name} as a board', onTap: () => state.openWorkBoard(project.key)),
                ],
              ),
            ),
            if (epics.isEmpty)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: LivePalette.quiet))),
                child: Text('No epics for this team yet. Add one with + or tell the board.', style: workSans(13, color: LivePalette.muted)),
              ),
            for (final e in epics) _EpicRow(epic: e, narrow: narrow),
          ],
        );
      }),
    );
  }
}

class _EpicRow extends StatelessWidget {
  const _EpicRow({required this.epic, required this.narrow});
  final WorkEpic epic;
  final bool narrow;

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final WorkBoard b = state.work;
    final bool open = state.workExpanded.contains(epic.key);
    final List<WorkIssue> issues = b.issuesOf(epic.key);
    final int asks = issues.where((i) => i.waiting).length;
    final bool running = issues.any((i) => i.running);
    final WorkCounts counts = b.countsOf(epic);
    final WorkTeam team = b.team(epic.team);
    return Container(
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: LivePalette.quiet))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            expanded: open,
            button: true,
            child: InkWell(
              borderRadius: BorderRadius.circular(EstateShape.card),
              onTap: () => state.toggleWorkEpic(epic.key),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                child: Row(
                  spacing: 12,
                  children: [
                    AnimatedRotation(
                      turns: open ? 0.25 : 0,
                      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 160),
                      child: const Icon(Icons.chevron_right, size: 16, color: LivePalette.inkSoft),
                    ),
                    SizedBox(width: narrow ? 44 : 56, child: Text(epic.key, style: workMono(12, color: LivePalette.inkSoft))),
                    Expanded(
                      child: Row(
                        spacing: 8,
                        children: [
                          Flexible(child: Text(epic.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: workSans(14, weight: FontWeight.w600))),
                          if (asks > 0)
                            Flexible(
                              child: Container(
                                height: 20,
                                padding: const EdgeInsets.symmetric(horizontal: 8),
                                decoration: BoxDecoration(color: WorkPalette.askSoft, borderRadius: BorderRadius.circular(EstateShape.card)),
                                child: Center(
                                  widthFactor: 1,
                                  child: Text('$asks asks you', maxLines: 1, overflow: TextOverflow.ellipsis, style: workSans(11, color: WorkPalette.askInk, weight: FontWeight.w600)),
                                ),
                              ),
                            )
                          else if (running)
                            const Tooltip(message: 'An agent is working on it', child: PulseDot()),
                        ],
                      ),
                    ),
                    if (!narrow) ...[
                      SizedBox(
                        width: 104,
                        child: Row(spacing: 6, children: [Dot(WorkPalette.hex(team.color), size: 7), Flexible(child: Text(team.label, overflow: TextOverflow.ellipsis, style: workSans(12, color: LivePalette.inkSoft)))]),
                      ),
                      SizedBox(width: 168, child: StackedBar(counts)),
                    ],
                    SizedBox(width: 48, child: Text('${counts.done}/${counts.total}', textAlign: TextAlign.right, style: workMono(12, color: LivePalette.ink))),
                    if (!narrow) SizedBox(width: 56, child: Text(epic.target, textAlign: TextAlign.right, style: workMono(12))),
                  ],
                ),
              ),
            ),
          ),
          if (open)
            Padding(
              padding: const EdgeInsets.fromLTRB(32, 2, 0, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  _Lanes(issues: issues),
                  Wrap(
                    spacing: 4,
                    children: [
                      TextButton.icon(
                        style: TextButton.styleFrom(foregroundColor: LivePalette.ink, padding: const EdgeInsets.symmetric(horizontal: 8)),
                        onPressed: () => showNewWork(context, state, epic: epic.key),
                        icon: const Icon(Icons.add, size: 16),
                        label: Text('Add issue', style: workSans(13, weight: FontWeight.w600)),
                      ),
                      TextButton(
                        style: TextButton.styleFrom(foregroundColor: LivePalette.ink, padding: const EdgeInsets.symmetric(horizontal: 8)),
                        onPressed: () => state.openWorkBoard(epic.project, epic: epic.key),
                        child: Text('Open ${epic.key} →', style: workSans(13, weight: FontWeight.w600)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// An open epic's four lanes: backlog, todo, in progress, review.
class _Lanes extends StatelessWidget {
  const _Lanes({required this.issues});
  final List<WorkIssue> issues;

  static const List<WorkStatus> lanes = [WorkStatus.backlog, WorkStatus.todo, WorkStatus.doing, WorkStatus.review];

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final bool stacked = c.maxWidth < 560;
        final List<Widget> boxes = [for (final s in lanes) _Lane(status: s, issues: [for (final i in issues) if (i.status == s) i])];
        if (stacked) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: boxes);
        return IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: [for (final w in boxes) Expanded(child: w)]));
      });
}

class _Lane extends StatelessWidget {
  const _Lane({required this.status, required this.issues});
  final WorkStatus status;
  final List<WorkIssue> issues;

  @override
  Widget build(BuildContext context) => Container(
        constraints: const BoxConstraints(minHeight: 64),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: WorkPalette.lane, borderRadius: BorderRadius.circular(EstateShape.card)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 6,
          children: [
            Row(spacing: 6, children: [Dot(WorkPalette.statusDot(status), size: 7), Text('${status.label} · ${issues.length}', style: workMono(10.5, color: LivePalette.inkSoft, spacing: 0.6))]),
            for (final i in issues) _MiniCard(issue: i),
          ],
        ),
      );
}

class _MiniCard extends StatelessWidget {
  const _MiniCard({required this.issue});
  final WorkIssue issue;

  @override
  Widget build(BuildContext context) {
    final (String flag, Color color) = issue.waiting
        ? ('ASKS YOU', WorkPalette.askInk)
        : issue.running
            ? ('RUNNING', WorkPalette.runInk)
            : issue.paused
                ? ('PAUSED', WorkPalette.reviewInk)
                : (issue.assignee == 'unassigned' ? '' : issue.assignee, LivePalette.muted);
    return Material(
      key: ValueKey('work-mini-${issue.id}'),
      color: LivePalette.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(EstateShape.card), side: const BorderSide(color: LivePalette.hair)),
      child: InkWell(
        borderRadius: BorderRadius.circular(EstateShape.card),
        onTap: () => ConsoleScope2.of(context).openWorkIssue(issue.id),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 3,
            children: [
              Row(spacing: 6, children: [
                Text('#${issue.id}', style: workMono(10.5, color: LivePalette.inkSoft)),
                PriChip(issue.priority),
                const Spacer(),
                Flexible(child: Text(flag, overflow: TextOverflow.ellipsis, style: workMono(10.5, color: color, weight: FontWeight.w500))),
              ]),
              Text(issue.title, style: workSans(12.5, height: 1.28)),
            ],
          ),
        ),
      ),
    );
  }
}

// ---- the board ----

/// Board 12's board view: one project's work in four columns (inbox, todo, in progress, review),
/// filtered by epic and team; backlog and done are counted, not drawn.
class WorkKanban extends StatelessWidget {
  const WorkKanban({super.key});

  static const List<WorkStatus> columns = [WorkStatus.inbox, WorkStatus.todo, WorkStatus.doing, WorkStatus.review];

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final WorkBoard b = state.work;
    if (b.projects.isEmpty) return Center(child: Text('No projects yet. New → Project makes one.', style: workSans(14, color: LivePalette.muted)));
    final String project = b.project(state.workProject) != null ? state.workProject : b.projects.first.key;
    final List<WorkEpic> epicsShown = [for (final e in b.epicsOf(project)) if (state.workTeam == 'all' || e.team == state.workTeam) e];
    final List<WorkEpic> inScope = [for (final e in epicsShown) if (state.workEpic == 'all' || e.key == state.workEpic) e];
    final Set<String> scope = {for (final e in inScope) e.key};
    final WorkCounts counts = inScope.fold(const WorkCounts(), (a, e) => a + b.countsOf(e));
    // inbox arrivals belong to the project; with an epic chosen, only those triage files there
    bool shown(WorkIssue i) =>
        i.status == WorkStatus.inbox ? i.project == project && (state.workEpic == 'all' || i.suggest == state.workEpic) : i.epic != null && scope.contains(i.epic);
    final List<WorkIssue> issues = [for (final i in b.issues) if (shown(i)) i];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Overline('Project'),
            for (final p in b.projects) WorkFilterChip(label: p.name, on: p.key == project, onTap: () => state.setWorkProject(p.key)),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Overline('Epic'),
                  WorkFilterChip(label: 'All epics', on: state.workEpic == 'all', onTap: () => state.setWorkEpic('all')),
                  for (final e in epicsShown) WorkFilterChip(label: e.key, on: state.workEpic == e.key, onTap: () => state.setWorkEpic(e.key)),
                ],
              ),
            ),
            Padding(padding: const EdgeInsets.only(top: 8, left: 12), child: Text('backlog ${counts.backlog} · done ${counts.done}', style: workMono(12, color: LivePalette.inkSoft))),
          ],
        ),
        const SizedBox(height: 14),
        Expanded(
          child: LayoutBuilder(builder: (context, c) {
            // a new issue from a column lands there: the inbox, or Todo under the chosen (or first) epic
            final String? epicForNew = state.workEpic != 'all' ? state.workEpic : inScope.firstOrNull?.key;
            VoidCallback? add(WorkStatus s) => switch (s) {
                  WorkStatus.inbox => () => showNewWork(context, state, project: project),
                  WorkStatus.todo when epicForNew != null => () => showNewWork(context, state, project: project, epic: epicForNew),
                  _ => null,
                };
            final List<Widget> cols = [for (final s in columns) _Column(status: s, issues: [for (final i in issues) if (i.status == s) i], onAdd: add(s))];
            if (c.maxWidth >= 760) return Row(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [for (final w in cols) Expanded(child: w)]);
            return ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: cols.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, i) => SizedBox(width: 260, child: cols[i]),
            );
          }),
        ),
      ],
    );
  }
}

class _Column extends StatelessWidget {
  const _Column({required this.status, required this.issues, this.onAdd});
  final WorkStatus status;
  final List<WorkIssue> issues;

  /// A new issue in this column, where one can start here.
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: LivePalette.low, borderRadius: BorderRadius.circular(EstateShape.card)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                spacing: 6,
                children: [
                  Dot(WorkPalette.statusDot(status)),
                  Expanded(child: Text(status.label, style: workMono(11, color: LivePalette.ink, weight: FontWeight.w500, spacing: 0.8))),
                  Text('${issues.length}', style: workMono(11, color: LivePalette.inkSoft)),
                  if (onAdd != null)
                    SizedBox(
                      width: 28,
                      height: 28,
                      child: IconButton(
                        key: ValueKey('work-add-${status.name}'),
                        tooltip: 'New issue in ${status == WorkStatus.inbox ? 'the inbox' : status.label[0] + status.label.substring(1).toLowerCase()}',
                        padding: EdgeInsets.zero,
                        iconSize: 18,
                        onPressed: onAdd,
                        icon: const Icon(Icons.add),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: issues.isEmpty
                  ? Text('Nothing here.', style: workSans(12.5, color: LivePalette.muted))
                  : ListView.separated(
                      padding: EdgeInsets.zero,
                      itemCount: issues.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, i) => BoardCardView(issue: issues[i]),
                    ),
            ),
          ],
        ),
      );
}

/// One issue on the board: its kind, number and priority; what it is and where it belongs; what
/// the agent holds now, the question it waits on, or where triage would file it; its checks;
/// who, the diff, the spend and the age.
class BoardCardView extends StatelessWidget {
  const BoardCardView({super.key, required this.issue});
  final WorkIssue issue;

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final WorkBoard b = state.work;
    final WorkEpic? epic = b.epic(issue.epic);
    final bool inbox = issue.status == WorkStatus.inbox;
    final WorkAsk? ask = issue.ask;
    final WorkRun? run = issue.running ? issue.run : null;
    return Material(
      key: ValueKey('work-card-${issue.id}'),
      color: issue.waiting ? WorkPalette.askGround : LivePalette.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(EstateShape.card),
        side: BorderSide(color: issue.waiting ? WorkPalette.askBorder : run != null ? WorkPalette.runBorder : LivePalette.hair, width: issue.waiting || run != null ? 1.5 : 1),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(EstateShape.card),
        onTap: () => state.openWorkIssue(issue.id),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Row(spacing: 6, children: [
            KindChip(issue.kind),
            Text('#${issue.id}', style: workMono(11, color: LivePalette.inkSoft)),
            PriChip(issue.priority),
            // the badge takes the rest of the line, scaled down in a narrow column rather than cut
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: issue.waiting || run != null || issue.paused
                    ? FittedBox(
                        fit: BoxFit.scaleDown,
                        child: issue.waiting
                            ? const AsksBadge()
                            : run != null
                                ? const RunningBadge()
                                : const StatePill('PAUSED', fg: WorkPalette.reviewInk, bg: WorkPalette.reviewSoft, dot: WorkPalette.reviewDot),
                      )
                    : null,
              ),
            ),
          ]),
          Text(issue.title, style: workSans(14, weight: FontWeight.w600, height: 1.36)),
          Row(
            spacing: 4,
            children: [
              Expanded(child: Text(inbox ? 'unsorted · ${issue.project}' : '${issue.epic} · ${epic?.title ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: workSans(11.5, color: LivePalette.muted))),
              if (issue.links.isNotEmpty) Tooltip(message: '${issue.links.length} link${issue.links.length == 1 ? '' : 's'}', child: const Icon(Icons.link, size: 14, color: LivePalette.muted)),
              if (issue.thread.any((m) => m.who != 'board')) const Tooltip(message: 'Comments', child: Icon(Icons.chat_bubble_outline, size: 13, color: LivePalette.muted)),
            ],
          ),
          if (run != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(color: LivePalette.low, borderRadius: BorderRadius.circular(EstateShape.control)),
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: run.tool, style: workMono(11, color: WorkPalette.runInk, weight: FontWeight.w500)),
                  TextSpan(text: ' ${run.file}', style: workMono(11, color: LivePalette.inkSoft)),
                ]),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          if (ask != null)
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: LivePalette.white, borderRadius: BorderRadius.circular(EstateShape.card), border: Border.all(color: WorkPalette.askHair)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: [
                  Text(ask.question, style: workSans(12.5, weight: FontWeight.w600, height: 1.36)),
                  AskOptions(ask: ask, onPick: (o) => state.answerWorkAsk(issue.id, o)),
                ],
              ),
            ),
          if (inbox && issue.suggest != null)
            Row(
              children: [
                Expanded(
                  child: Text.rich(TextSpan(children: [
                    TextSpan(text: 'triage suggests ', style: workSans(12, color: LivePalette.muted)),
                    TextSpan(text: issue.suggest, style: workSans(12, weight: FontWeight.w600)),
                  ])),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: LivePalette.ink,
                    foregroundColor: LivePalette.white,
                    minimumSize: const Size(0, 28),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    shape: EstateShape.controlBorder,
                    textStyle: workSans(12, weight: FontWeight.w600),
                  ),
                  onPressed: () => state.fileWorkIssue(issue.id),
                  child: const Text('File it'),
                ),
              ],
            ),
          if (issue.checks.isNotEmpty) Wrap(spacing: 6, runSpacing: 6, children: [for (final c in issue.checks) CheckChip(c)]),
          Row(
            spacing: 6,
            children: [
              Expanded(child: Align(alignment: Alignment.centerLeft, child: Assignee(issue.assignee))),
              if (issue.added != null) Text('+${issue.added}', style: workMono(11, color: WorkPalette.passInk)),
              if (issue.deleted != null) Text('−${issue.deleted}', style: workMono(11, color: WorkPalette.askInk)),
              if (issue.cost != null) Text(dollars(issue.cost!), style: workMono(11, color: LivePalette.ink)),
              Text(issue.age, style: workMono(11)),
            ],
          ),
        ],
      ),
        ),
      ),
    );
  }
}
