import 'package:material_ui/material_ui.dart';

import '../../theme/estate_theme.dart';
import '../console_state.dart';
import '../frame/live_frame.dart';
import '../live/palette.dart';
import '../model/work.dart';
import 'board_chat.dart';
import 'new_work.dart';
import 'work_palette.dart';
import 'work_widgets.dart';

/// Board 15: one issue's page. The way back (Portfolio › project › epic › #id) and its state;
/// then the issue (kind, priority, epic, team, title, what it is, the question it waits on), the
/// agent's run step by step, and the change; beside them its properties, each one a menu that
/// changes it, its links (design canvases, pull requests, runs, docs), the budget and checks, and
/// what you can do: pause the run, take it over. The thread beside the page (the supporting pane)
/// is its comments and what happened to it.
class IssuePage extends StatelessWidget {
  const IssuePage({super.key, required this.issue});
  final WorkIssue issue;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Header(issue: issue),
          const SizedBox(height: 14),
          Expanded(
            child: LayoutBuilder(builder: (context, c) {
              final bool wide = c.maxWidth >= 860;
              final List<Widget> main = [_TheIssue(issue: issue), _TheRun(issue: issue), if (_TheChange.shows(issue)) _TheChange(issue: issue)];
              final List<Widget> side = [_Properties(issue: issue), _Links(issue: issue), if (issue.cost != null || issue.cap != null || issue.checks.isNotEmpty) _Budget(issue: issue), _Actions(issue: issue)];
              return SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: 32),
                child: wide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 20,
                        children: [
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 16, children: main)),
                          SizedBox(width: 320, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 16, children: side)),
                        ],
                      )
                    : Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 16, children: [main.first, ...side.take(2), ...main.skip(1), ...side.skip(2)]),
              );
            }),
          ),
        ],
      );
}

/// The issue's thread as the page's supporting pane: comments, the agent's notes and what
/// happened, newest at the foot; what you write is a comment on the issue.
Widget issueThread(ConsoleState state, WorkIssue issue) => BoardChat(
      key: ValueKey('issue-thread-${issue.id}'),
      overline: issue.byAgent ? 'The thread · #${issue.id} with ${issue.assignee}' : 'The thread · #${issue.id}',
      title: issue.byAgent ? 'Talk to the agent doing it.' : 'Comments, decisions, links.',
      placeholder: 'Comment on #${issue.id}',
      inputLabel: 'Comment on #${issue.id}',
      suggestions: const [],
      messages: issue.thread,
      isMine: state.workMine,
      empty: 'No comments yet. What you write here stays with #${issue.id}.',
      onSend: (text) => state.commentWorkIssue(issue.id, text),
      onClose: state.togglePane,
    );

// ---- the head ----

class _Header extends StatelessWidget {
  const _Header({required this.issue});
  final WorkIssue issue;

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final WorkBoard b = state.work;
    final WorkProject? project = b.project(issue.project);
    final WorkEpic? epic = b.epic(issue.epic);
    Widget crumb(String text, VoidCallback onTap) => TextButton(
          style: TextButton.styleFrom(foregroundColor: LivePalette.inkSoft, minimumSize: const Size(0, 36), padding: const EdgeInsets.symmetric(horizontal: 8)),
          onPressed: onTap,
          child: Text(text, style: workSans(13, color: LivePalette.inkSoft, weight: FontWeight.w500)),
        );
    final Widget sep = Text('›', style: workSans(13, color: LivePalette.muted));
    final Widget back = IconButton(tooltip: 'Back', onPressed: state.closeWorkIssue, icon: const Icon(Icons.arrow_back, size: 20));
    final List<Widget> acts = [
      IssueStatePill(issue: issue),
      PillButton(label: 'Edit', tooltip: 'Edit the title, description and branch', leading: const Icon(Icons.edit_outlined, size: 16), onTap: () => showNewWork(context, state, editing: issue)),
      if (!state.paneOpen) const PaneButton(),
    ];
    final Widget crumbs = Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        crumb('Portfolio', () {
          state.closeWorkIssue();
          state.pickWorkTab(WorkTab.portfolio);
        }),
        sep,
        if (project != null) ...[crumb(project.name, () => state.openWorkBoard(project.key)), sep],
        if (epic != null) ...[crumb(epic.key, () => state.openWorkBoard(epic.project, epic: epic.key)), sep],
        Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Text('#${issue.id}', style: workMono(13, color: LivePalette.ink, weight: FontWeight.w500))),
      ],
    );
    return LayoutBuilder(builder: (context, c) {
      // narrow: the way back on its own line, the state and what you can do under it
      if (c.maxWidth < 640) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 6,
          children: [
            Row(spacing: 6, children: [back, Expanded(child: crumbs)]),
            Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: acts),
          ],
        );
      }
      return Row(spacing: 6, children: [back, Expanded(child: crumbs), ...acts]);
    });
  }
}

/// Where an issue is, in a pill: it asks you, it runs, it is paused, it is yours, or its status.
class IssueStatePill extends StatelessWidget {
  const IssueStatePill({super.key, required this.issue});
  final WorkIssue issue;

  @override
  Widget build(BuildContext context) {
    final String me = ConsoleScope2.of(context).work.me;
    if (issue.waiting) return const AsksBadge();
    if (issue.running) return const RunningBadge();
    if (issue.paused) return const StatePill('PAUSED', fg: WorkPalette.reviewInk, bg: WorkPalette.reviewSoft, dot: WorkPalette.reviewDot);
    if (issue.assignee == me && issue.status == WorkStatus.doing) return const StatePill('YOURS', fg: LivePalette.ink, bg: LivePalette.tonal, dot: LivePalette.ink);
    return StatePill(issue.status.label, fg: LivePalette.inkSoft, bg: LivePalette.quiet, dot: WorkPalette.statusDot(issue.status));
  }
}

// ---- the main column ----

/// A white section with the boards' corners.
class _Card extends StatelessWidget {
  const _Card({required this.children, this.label});
  final List<Widget> children;
  final String? label;

  @override
  Widget build(BuildContext context) => Semantics(
        container: true,
        label: label,
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
          decoration: BoxDecoration(color: LivePalette.white, borderRadius: BorderRadius.circular(EstateShape.card), border: Border.all(color: LivePalette.hair)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
        ),
      );
}

class _CardHead extends StatelessWidget {
  const _CardHead(this.title, {this.trailing});
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(children: [Expanded(child: Text(title, style: workSans(15, weight: FontWeight.w600))), ?trailing]),
      );
}

class _TheIssue extends StatelessWidget {
  const _TheIssue({required this.issue});
  final WorkIssue issue;

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final WorkBoard b = state.work;
    final WorkEpic? epic = b.epic(issue.epic);
    final WorkAsk? ask = issue.ask;
    final String where = epic == null ? '${issue.project} INBOX' : '${epic.key} · ${b.team(epic.team).label.toUpperCase()}';
    return _Card(
      label: 'The issue',
      children: [
        Overline('${issue.kind.label} · ${issue.pri} · $where'),
        const SizedBox(height: 8),
        SelectableText(issue.title, style: workSerif(30, height: 1.2)),
        const SizedBox(height: 10),
        if (issue.description.isNotEmpty)
          SelectableText(issue.description, style: workSans(15, color: LivePalette.inkSoft, height: 1.5))
        else
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: LivePalette.inkSoft, padding: const EdgeInsets.symmetric(horizontal: 4)),
              onPressed: () => showNewWork(context, state, editing: issue),
              icon: const Icon(Icons.notes, size: 18),
              label: Text('Say what it is, and what done looks like', style: workSans(14, color: LivePalette.inkSoft)),
            ),
          ),
        if (ask != null) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: WorkPalette.askGround, borderRadius: BorderRadius.circular(EstateShape.card), border: Border.all(color: WorkPalette.askBorder, width: 1.5)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                Row(spacing: 8, children: [const AsksBadge(), Text('${issue.assignee} waits on you', style: workSans(12.5, color: WorkPalette.askInk))]),
                Text(ask.question, style: workSans(15, weight: FontWeight.w600, height: 1.36)),
                AskOptions(ask: ask, roomy: true, onPick: (o) => state.answerWorkAsk(issue.id, o)),
              ],
            ),
          ),
        ],
        if (issue.status == WorkStatus.inbox) ...[
          const SizedBox(height: 16),
          Row(
            spacing: 10,
            children: [
              Expanded(
                child: Text(issue.suggest == null ? 'Not filed yet. Choose its epic in the properties.' : 'Not filed yet. Triage suggests ${issue.suggest}.', style: workSans(13.5, color: LivePalette.inkSoft)),
              ),
              if (issue.suggest != null)
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: LivePalette.ink, foregroundColor: LivePalette.white),
                  onPressed: () => state.fileWorkIssue(issue.id),
                  child: Text('File under ${issue.suggest}'),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _TheRun extends StatelessWidget {
  const _TheRun({required this.issue});
  final WorkIssue issue;

  /// A step as the run stands now: the running step pauses with the run, and is yours once you
  /// took it over.
  static String _state(WorkIssue i, WorkStep s, String me) {
    if (s.state != 'running') return s.state;
    if (i.paused) return 'paused';
    if (i.run == null) return i.assignee == me ? 'mine' : 'pending';
    return 'running';
  }

  @override
  Widget build(BuildContext context) {
    final String me = ConsoleScope2.of(context).work.me;
    final WorkRun? run = issue.run;
    final List<WorkStep> steps = issue.steps.isNotEmpty
        ? issue.steps
        : run != null
            ? [WorkStep(run.tool, run.file, run.paused ? 'paused' : 'now', run.paused ? 'paused' : 'running')]
            : const [];
    final String words = issue.assignee == 'unassigned'
        ? 'Nobody is on it. Assign the builder and it starts.'
        : issue.assignee == 'from the estate'
            ? 'An arrival from the estate. File it and assign it.'
            : issue.byAgent
                ? '${issue.assignee} has not started on it.'
                : '${issue.assignee == me ? 'You hold' : '${issue.assignee} holds'} it; no agent is running on it.';
    return _Card(
      label: 'The run',
      children: [
        _CardHead('The run', trailing: steps.isEmpty ? null : Overline('${issue.assignee} · ${issue.age}')),
        if (steps.isEmpty)
          Text(words, style: workSans(13.5, color: LivePalette.muted))
        else
          for (final (i, s) in steps.indexed) _Step(step: s, state: _state(issue, s, me), last: i == steps.length - 1),
      ],
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.step, required this.state, required this.last});
  final WorkStep step;
  final String state;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final Widget icon = switch (state) {
      'done' => Container(width: 20, height: 20, decoration: const BoxDecoration(color: LivePalette.ink, shape: BoxShape.circle), child: const Icon(Icons.check, size: 13, color: LivePalette.white)),
      'running' => Container(
          width: 20,
          height: 20,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: LivePalette.white, shape: BoxShape.circle, border: Border.all(color: WorkPalette.runDot, width: 2)),
          child: const PulseDot(size: 8),
        ),
      'paused' => Container(
          width: 20,
          height: 20,
          decoration: BoxDecoration(color: LivePalette.white, shape: BoxShape.circle, border: Border.all(color: WorkPalette.reviewDot, width: 2)),
          child: const Icon(Icons.pause, size: 11, color: WorkPalette.reviewDot),
        ),
      'mine' => Container(
          width: 20,
          height: 20,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: LivePalette.white, shape: BoxShape.circle, border: Border.all(color: LivePalette.ink, width: 2)),
          child: const Dot(LivePalette.ink, size: 6),
        ),
      _ => Container(width: 20, height: 20, decoration: BoxDecoration(color: LivePalette.white, shape: BoxShape.circle, border: Border.all(color: WorkPalette.faint, width: 1.5))),
    };
    final (String t, Color tc) = switch (state) {
      'running' => ('running', WorkPalette.runInk),
      'paused' => ('paused', WorkPalette.reviewInk),
      'mine' => ('handed to you', LivePalette.ink),
      _ => (step.t, LivePalette.muted),
    };
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          SizedBox(
            width: 20,
            child: Column(children: [
              icon,
              if (!last) Expanded(child: Container(width: 1.5, color: state == 'done' ? LivePalette.ink : LivePalette.border)),
            ]),
          ),
          SizedBox(width: 44, child: Padding(padding: const EdgeInsets.only(top: 2), child: Text(step.verb, style: workMono(12, color: LivePalette.ink, weight: FontWeight.w500)))),
          Expanded(child: Padding(padding: const EdgeInsets.only(top: 1, bottom: 14), child: Text(step.what, style: workSans(13.5, color: state == 'pending' ? LivePalette.muted : LivePalette.ink, height: 1.4)))),
          Padding(padding: const EdgeInsets.only(top: 3), child: Text(t, style: workMono(11, color: tc, weight: state == 'running' || state == 'paused' ? FontWeight.w500 : FontWeight.w400))),
        ],
      ),
    );
  }
}

class _TheChange extends StatelessWidget {
  const _TheChange({required this.issue});
  final WorkIssue issue;

  static bool shows(WorkIssue i) => i.diff.isNotEmpty || i.added != null || i.branch != null;

  @override
  Widget build(BuildContext context) => _Card(
        label: 'The change',
        children: [
          _CardHead('The change',
              trailing: Wrap(spacing: 10, children: [
                if (issue.added != null) Text('+${issue.added}', style: workMono(12, color: WorkPalette.passInk, weight: FontWeight.w500)),
                if (issue.deleted != null) Text('−${issue.deleted}', style: workMono(12, color: WorkPalette.askInk, weight: FontWeight.w500)),
              ])),
          if (issue.branch != null) Padding(padding: const EdgeInsets.only(bottom: 10), child: Row(spacing: 6, children: [const Icon(Icons.alt_route, size: 16, color: LivePalette.muted), Text(issue.branch!, style: workMono(12, color: LivePalette.inkSoft))])),
          if (issue.diff.isNotEmpty)
            ClipRRect(
              borderRadius: BorderRadius.circular(EstateShape.card),
              child: Container(
                decoration: BoxDecoration(color: LivePalette.paper, border: Border.all(color: LivePalette.hair), borderRadius: BorderRadius.circular(EstateShape.card)),
                padding: const EdgeInsets.symmetric(vertical: 8),
                // each line tinted the width of the box, or of the longest line when that is wider
                child: LayoutBuilder(
                  builder: (context, c) => SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minWidth: c.maxWidth),
                      child: IntrinsicWidth(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final l in issue.diff)
                              Container(
                                color: l.startsWith('+') ? WorkPalette.passSoft : l.startsWith('-') ? WorkPalette.askSoft : null,
                                padding: const EdgeInsets.only(left: 12, right: 16),
                                child: Text(
                                  '${l.isEmpty ? ' ' : l[0] == '-' ? '−' : l[0]}  ${l.length > 1 ? l.substring(1) : ''}',
                                  style: workMono(12, color: l.startsWith('-') ? WorkPalette.askInk : LivePalette.ink).copyWith(height: 1.65),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            )
          else if (issue.branch == null)
            Text('No change yet.', style: workSans(13.5, color: LivePalette.muted)),
        ],
      );
}

// ---- the side column ----

/// One property: its name, its value, and (when it can change) a menu of what it can be.
class _Prop<T> extends StatelessWidget {
  const _Prop(this.label, {required this.value, this.entries, this.onPick, this.shown});
  final String label;
  final String value;
  final Widget? shown;
  final List<(T, String)>? entries;
  final void Function(T value)? onPick;

  @override
  Widget build(BuildContext context) {
    final List<(T, String)>? menu = entries;
    Widget row(VoidCallback? onTap) => InkWell(
          key: ValueKey('issue-prop-${label.toLowerCase()}'),
          borderRadius: BorderRadius.circular(EstateShape.card),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(
                spacing: 8,
                children: [
                  SizedBox(width: 76, child: Text(label, style: workSans(12.5, color: LivePalette.muted))),
                  Expanded(child: shown ?? Text(value, maxLines: 2, overflow: TextOverflow.ellipsis, style: workSans(13.5, weight: FontWeight.w500))),
                  if (menu != null) const Icon(Icons.expand_more, size: 18, color: LivePalette.muted),
                ],
              ),
            ),
          ),
        );
    if (menu == null || onPick == null) return row(null);
    return MenuAnchor(
      menuChildren: [
        for (final (v, l) in menu) MenuItemButton(onPressed: () => onPick!(v), child: Padding(padding: const EdgeInsets.only(right: 12), child: Text(l, style: workSans(13.5)))),
      ],
      builder: (context, controller, _) => Semantics(button: true, label: '$label: $value', child: row(() => controller.isOpen ? controller.close() : controller.open())),
    );
  }
}

class _Properties extends StatelessWidget {
  const _Properties({required this.issue});
  final WorkIssue issue;

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final WorkBoard b = state.work;
    final WorkEpic? epic = b.epic(issue.epic);
    final WorkProject? project = b.project(issue.project);
    final WorkTeam? team = epic == null ? null : b.team(epic.team);
    List<(String, String)> who({required String none}) => [
          ('unassigned', none),
          for (final (i, p) in b.people.indexed) (p, i == 0 ? '$p (you)' : p),
          for (final a in b.agents) (a, '$a · agent'),
        ];
    final bool inbox = issue.status == WorkStatus.inbox;
    return _Card(
      label: 'Properties',
      children: [
        _Prop<WorkStatus>(
          'Status',
          value: inbox ? 'Inbox · not filed' : issue.status.label[0] + issue.status.label.substring(1).toLowerCase(),
          shown: Row(spacing: 6, children: [
            Dot(WorkPalette.statusDot(issue.status), size: 7),
            Flexible(child: Text(inbox ? 'Inbox · not filed' : issue.status.label[0] + issue.status.label.substring(1).toLowerCase(), style: workSans(13.5, weight: FontWeight.w500))),
          ]),
          // an inbox arrival is filed under an epic first
          entries: inbox ? null : [for (final s in WorkStatus.values) if (s != WorkStatus.inbox) (s, s.label[0] + s.label.substring(1).toLowerCase())],
          onPick: (s) => state.workDo(MoveIssue(issue.id, s)),
        ),
        _Prop<int>('Priority', value: issue.pri, entries: [for (final p in [0, 1, 2, 3]) (p, 'P$p')], onPick: (p) => state.workDo(EditIssue(issue.id, priority: p))),
        _Prop<WorkKind>('Kind', value: issue.kind.label, entries: [for (final k in WorkKind.values) if (k != WorkKind.alert) (k, k.label)], onPick: (k) => state.workDo(EditIssue(issue.id, kind: k))),
        _Prop<String>(
          'Epic',
          value: epic == null ? 'None yet' : '${epic.key} · ${epic.title}',
          entries: [for (final e in b.epicsOf(issue.project)) (e.key, '${e.key} · ${e.title}')],
          onPick: (k) => state.workDo(EditIssue(issue.id, epic: k)),
        ),
        _Prop<String>('Project', value: project?.name ?? issue.project),
        if (team != null) _Prop<String>('Team', value: team.label, shown: Row(spacing: 6, children: [Dot(WorkPalette.hex(team.color), size: 7), Text(team.label, style: workSans(13.5, weight: FontWeight.w500))])),
        const Padding(padding: EdgeInsets.symmetric(vertical: 6), child: Divider(height: 1, color: LivePalette.quiet)),
        _Prop<String>(
          'Assignee',
          value: issue.assignee,
          shown: Assignee(issue.assignee, size: 13),
          entries: who(none: 'Nobody'),
          onPick: (w) => state.workDo(AssignIssue(issue.id, w)),
        ),
        _Prop<String>(
          'Reviewer',
          value: issue.reviewer ?? 'Nobody yet',
          shown: issue.reviewer == null ? Text('Nobody yet', style: workSans(13.5, color: LivePalette.muted)) : Assignee(issue.reviewer!, size: 13),
          entries: [for (final (v, l) in who(none: 'Nobody')) (v == 'unassigned' ? '' : v, l)],
          onPick: (w) => state.workDo(EditIssue(issue.id, reviewer: w)),
        ),
        _Prop<String>('Branch', value: issue.branch ?? '—', shown: Text(issue.branch ?? '—', style: workMono(12.5, color: LivePalette.inkSoft))),
      ],
    );
  }
}

class _Links extends StatelessWidget {
  const _Links({required this.issue});
  final WorkIssue issue;

  static IconData icon(WorkLinkKind k) => switch (k) {
        WorkLinkKind.canvas => Icons.draw_outlined,
        WorkLinkKind.pr => Icons.merge_type,
        WorkLinkKind.run => Icons.play_circle_outline,
        WorkLinkKind.doc => Icons.description_outlined,
        WorkLinkKind.link => Icons.link,
      };

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    return _Card(
      label: 'Links',
      children: [
        _CardHead('Links',
            trailing: TextButton.icon(
              key: const ValueKey('issue-add-link'),
              style: TextButton.styleFrom(foregroundColor: LivePalette.ink, minimumSize: const Size(0, 36)),
              onPressed: () => showAddLink(context, state, issue),
              icon: const Icon(Icons.add_link, size: 18),
              label: const Text('Add link'),
            )),
        if (issue.links.isEmpty)
          Text('Nothing linked. Add the design canvas, the pull request, a doc.', style: workSans(13, color: LivePalette.muted))
        else
          for (final l in issue.links)
            InkWell(
              borderRadius: BorderRadius.circular(EstateShape.card),
              onTap: () => state.openUrl(l.url, what: l.title),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                child: Row(
                  spacing: 10,
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(color: LivePalette.low, borderRadius: BorderRadius.circular(EstateShape.control)),
                      child: Icon(icon(l.kind), size: 18, color: LivePalette.inkSoft),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 2,
                        children: [
                          Text(l.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: workSans(13.5, weight: FontWeight.w500)),
                          Text('${l.kind.label} · ${Uri.tryParse(l.url)?.host ?? l.url}', maxLines: 1, overflow: TextOverflow.ellipsis, style: workMono(11)),
                        ],
                      ),
                    ),
                    const Icon(Icons.open_in_new, size: 16, color: LivePalette.muted),
                    IconButton(
                      tooltip: 'Remove the link',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => state.workDo(UnlinkIssue(issue.id, l.url)),
                      icon: const Icon(Icons.close, size: 16),
                    ),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}

/// Ask for an address (and a name for it) and link it to [issue].
Future<void> showAddLink(BuildContext context, ConsoleState state, WorkIssue issue) => showDialog<void>(
      context: context,
      builder: (dialog) => _AddLink(state: state, issue: issue),
    );

class _AddLink extends StatefulWidget {
  const _AddLink({required this.state, required this.issue});
  final ConsoleState state;
  final WorkIssue issue;

  @override
  State<_AddLink> createState() => _AddLinkState();
}

class _AddLinkState extends State<_AddLink> {
  final TextEditingController _url = TextEditingController();
  final TextEditingController _label = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _url.dispose();
    _label.dispose();
    super.dispose();
  }

  void _add() {
    final String u = _url.text.trim();
    final Uri? parsed = Uri.tryParse(u);
    if (parsed == null || !(parsed.isScheme('http') || parsed.isScheme('https')) || parsed.host.isEmpty) {
      setState(() => _error = 'A web address: https://…');
      return;
    }
    widget.state.workDo(LinkIssue(widget.issue.id, u, label: _label.text.trim().isEmpty ? null : _label.text.trim()));
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final WorkLinkKind kind = WorkLinkKind.of(_url.text.trim());
    return AlertDialog(
      backgroundColor: LivePalette.paper,
      title: Text('Link to #${widget.issue.id}', style: workSerif(26, height: 1.2)),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            TextField(
              key: const ValueKey('link-url'),
              controller: _url,
              autofocus: true,
              onChanged: (_) => setState(() => _error = null),
              onSubmitted: (_) => _add(),
              style: workMono(13, color: LivePalette.ink),
              decoration: InputDecoration(labelText: 'Address', hintText: 'https://claude.ai/artifact/…', errorText: _error, helperText: _url.text.trim().isEmpty ? null : 'Reads as a ${kind.label.toLowerCase()}'),
            ),
            TextField(
              key: const ValueKey('link-label'),
              controller: _label,
              onSubmitted: (_) => _add(),
              style: workSans(14),
              decoration: const InputDecoration(labelText: 'Name (optional)', hintText: 'Estate Console Redesign'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        FilledButton(
          key: const ValueKey('link-add'),
          style: FilledButton.styleFrom(backgroundColor: LivePalette.ink, foregroundColor: LivePalette.white),
          onPressed: _add,
          child: const Text('Link it'),
        ),
      ],
    );
  }
}

class _Budget extends StatelessWidget {
  const _Budget({required this.issue});
  final WorkIssue issue;

  @override
  Widget build(BuildContext context) {
    final double spent = issue.cost ?? 0;
    final double? cap = issue.cap;
    return _Card(
      label: 'Budget and checks',
      children: [
        if (issue.cost != null || cap != null) ...[
          const Overline('Budget'),
          const SizedBox(height: 6),
          Text.rich(TextSpan(children: [
            TextSpan(text: dollars(spent), style: workSerif(26)),
            TextSpan(text: cap == null ? '  spent' : '  of a ${dollars(cap)} cap', style: workSans(13, color: LivePalette.muted)),
          ])),
          if (cap != null && cap > 0) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(EstateShape.tag),
              child: LinearProgressIndicator(value: (spent / cap).clamp(0, 1).toDouble(), minHeight: 6, backgroundColor: WorkPalette.track, color: spent > cap * 0.8 ? WorkPalette.askDot : LivePalette.ink),
            ),
          ],
        ],
        if (issue.checks.isNotEmpty) ...[
          if (issue.cost != null || cap != null) const SizedBox(height: 16),
          const Overline('Checks'),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [for (final c in issue.checks) CheckChip(c)]),
        ],
      ],
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions({required this.issue});
  final WorkIssue issue;

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final String me = state.work.me;
    final WorkRun? run = issue.run;
    final ButtonStyle solid = FilledButton.styleFrom(backgroundColor: LivePalette.ink, foregroundColor: LivePalette.white, minimumSize: const Size.fromHeight(44));
    final ButtonStyle outline = OutlinedButton.styleFrom(foregroundColor: LivePalette.ink, minimumSize: const Size.fromHeight(44), side: const BorderSide(color: LivePalette.border));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        if (run != null && issue.ask == null)
          FilledButton(style: solid, onPressed: () => state.workDo(PauseRun(issue.id, pause: !run.paused)), child: Text(run.paused ? 'Resume the run' : 'Pause the run')),
        if (issue.assignee != me && issue.status != WorkStatus.inbox && issue.status != WorkStatus.done)
          OutlinedButton(style: outline, onPressed: () => state.workDo(TakeOver(issue.id)), child: const Text('Take it over'))
        else if (issue.assignee == me && issue.status != WorkStatus.done && state.work.agents.contains('builder'))
          OutlinedButton(style: outline, onPressed: () => state.workDo(AssignIssue(issue.id, 'builder')), child: const Text('Hand it to the builder')),
      ],
    );
  }
}
