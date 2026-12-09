import 'package:material_ui/material_ui.dart';

import '../../theme/estate_theme.dart';
import '../console_state.dart';
import '../live/palette.dart';
import '../model/work.dart';
import 'work_widgets.dart';

/// What the New form makes.
enum NewWorkKind {
  issue('Issue'),
  epic('Epic'),
  project('Project');

  const NewWorkKind(this.label);
  final String label;
}

/// New's work entries: an issue, an epic, a project. The top bar's New lists them first on
/// Work; the Work header's New (on a window too narrow for the top bar's) lists only them. On the
/// Board view a new issue starts in the board's project (and chosen epic).
List<Widget> workNewItems(BuildContext context, ConsoleState state) {
  final bool onBoard = state.workTab == WorkTab.board && state.workIssue == null;
  final String? issueEpic = state.workIssue != null ? state.work.issue(state.workIssue!)?.epic : (onBoard && state.workEpic != 'all' ? state.workEpic : null);
  final String? project = state.workIssue != null ? state.work.issue(state.workIssue!)?.project : (onBoard ? state.workProject : null);
  return [
    for (final (k, icon, words) in const [
      (NewWorkKind.issue, Icons.task_alt, 'Issue'),
      (NewWorkKind.epic, Icons.flag_outlined, 'Epic'),
      (NewWorkKind.project, Icons.folder_open_outlined, 'Project'),
    ])
      MenuItemButton(
        key: ValueKey('new:work-${k.name}'),
        leadingIcon: Icon(icon, size: 18),
        onPressed: () => showNewWork(context, state, kind: k, project: project, epic: k == NewWorkKind.issue ? issueEpic : null),
        child: Text(words),
      ),
  ];
}

/// Open the New form over the page: an issue (under an epic, or into a project's inbox), an epic
/// or a project; with [editing], that issue's words. [project], [epic] and [status] say where a
/// new issue goes. What the form makes goes through [ConsoleState.workDo], so the sample and the
/// stored board take it alike. A dialog on a wide window, the whole screen on a phone (M3).
Future<void> showNewWork(BuildContext context, ConsoleState state,
    {NewWorkKind kind = NewWorkKind.issue, String? project, String? epic, WorkStatus status = WorkStatus.todo, WorkIssue? editing}) {
  final bool phone = MediaQuery.sizeOf(context).width < 600;
  final Widget form = ConsoleScope2(
    state: state,
    child: NewWorkForm(kind: kind, project: project, epic: epic, status: status, editing: editing, phone: phone),
  );
  return showDialog<void>(
    context: context,
    builder: (_) => phone
        ? Dialog.fullscreen(backgroundColor: LivePalette.paper, child: form)
        : Dialog(
            backgroundColor: LivePalette.paper,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(EstateShape.pane)),
            child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 600, maxHeight: 760), child: form),
          ),
  );
}

class NewWorkForm extends StatefulWidget {
  const NewWorkForm({super.key, required this.kind, this.project, this.epic, this.status = WorkStatus.todo, this.editing, this.phone = false});
  final NewWorkKind kind;
  final String? project;
  final String? epic;
  final WorkStatus status;
  final WorkIssue? editing;
  final bool phone;

  @override
  State<NewWorkForm> createState() => _NewWorkFormState();
}

class _NewWorkFormState extends State<NewWorkForm> {
  late NewWorkKind _kind = widget.kind;
  late final TextEditingController _title = TextEditingController(text: widget.editing?.title ?? '');
  late final TextEditingController _description = TextEditingController(text: widget.editing?.description ?? '');
  late final TextEditingController _links = TextEditingController();
  late final TextEditingController _branch = TextEditingController(text: widget.editing?.branch ?? '');
  late final TextEditingController _target = TextEditingController();
  String? _project;

  /// The epic's key, or '' for the project's inbox.
  String _epic = '';
  WorkKind _issueKind = WorkKind.feat;
  int _priority = 2;
  late WorkStatus _status = widget.status;
  String _assignee = 'unassigned';
  String _team = 'product';
  String? _linkError;

  @override
  void initState() {
    super.initState();
    _title.addListener(() => setState(() {}));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_project != null) return;
    final WorkBoard b = ConsoleScope2.of(context).work;
    final WorkEpic? e = b.epic(widget.epic);
    _project = e?.project ?? (b.project(widget.project ?? '') != null ? widget.project : b.projects.firstOrNull?.key);
    _epic = e?.key ?? '';
    if (e != null) _team = e.team;
  }

  @override
  void dispose() {
    for (final c in [_title, _description, _links, _branch, _target]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _ready => _title.text.trim().isNotEmpty && (_kind == NewWorkKind.project || widget.editing != null || _project != null);

  String get _verb => widget.editing != null ? 'Save' : 'Create ${_kind.label.toLowerCase()}';

  /// The links box's addresses, one per line or space; null (and the error said) when one is not
  /// a web address.
  List<String>? _readLinks() {
    final List<String> out = [];
    for (final w in _links.text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty)) {
      final Uri? u = Uri.tryParse(w);
      if (u == null || !(u.isScheme('http') || u.isScheme('https')) || u.host.isEmpty) {
        setState(() => _linkError = 'Not a web address: $w');
        return null;
      }
      out.add(w);
    }
    setState(() => _linkError = null);
    return out;
  }

  void _submit() {
    if (!_ready) return;
    final ConsoleState state = ConsoleScope2.of(context);
    final String title = _title.text.trim();
    final WorkIssue? editing = widget.editing;
    if (editing != null) {
      state.workDo(EditIssue(editing.id, title: title, description: _description.text.trim(), branch: _branch.text.trim()));
    } else {
      switch (_kind) {
        case NewWorkKind.issue:
          final List<String>? links = _readLinks();
          if (links == null) return;
          state.workDo(AddIssue(_epic.isEmpty ? null : _epic, title,
              project: _project, kind: _issueKind, priority: _priority, description: _description.text.trim(), assignee: _assignee, status: _status, links: links));
        case NewWorkKind.epic:
          final String target = _target.text.trim();
          state.workDo(AddEpic(_project!, title, team: _team, target: target.isEmpty ? '—' : target));
        case NewWorkKind.project:
          state.workDo(AddProject(title));
      }
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final WorkBoard b = state.work;
    final WorkIssue? editing = widget.editing;
    final List<WorkEpic> epics = _project == null ? const [] : b.epicsOf(_project!);
    final bool inbox = _epic.isEmpty;

    Widget label(String text) => Padding(padding: const EdgeInsets.only(top: 14, bottom: 6), child: Overline(text));
    Widget field(TextEditingController c, String hint, {Key? key, int lines = 1, bool autofocus = false, String? error, bool mono = false}) => TextField(
          key: key,
          controller: c,
          autofocus: autofocus,
          minLines: lines,
          maxLines: lines == 1 ? 1 : lines + 4,
          style: mono ? workMono(13, color: LivePalette.ink) : workSans(14),
          onSubmitted: lines == 1 ? (_) => _submit() : null,
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: workSans(14, color: LivePalette.muted),
            errorText: error,
            filled: true,
            fillColor: LivePalette.white,
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(EstateShape.control), borderSide: const BorderSide(color: LivePalette.border)),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(EstateShape.control), borderSide: const BorderSide(color: LivePalette.border)),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(EstateShape.control), borderSide: const BorderSide(color: LivePalette.ink, width: 1.5)),
          ),
        );
    Widget menu<T>(String key, String title, T? value, List<(T, String)> entries, void Function(T) pick) => DropdownMenu<T>(
          key: ValueKey('new-work-$key'),
          expandedInsets: EdgeInsets.zero,
          label: Text(title),
          initialSelection: value,
          requestFocusOnTap: false,
          dropdownMenuEntries: [for (final (v, l) in entries) DropdownMenuEntry(value: v, label: l)],
          onSelected: (v) {
            if (v != null) setState(() => pick(v));
          },
        );
    Widget pair(Widget a, Widget b) => widget.phone
        ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [a, b])
        : Row(spacing: 12, children: [Expanded(child: a), Expanded(child: b)]);

    final List<Widget> body = [
      if (editing == null)
        SegmentedButton<NewWorkKind>(
          segments: [for (final k in NewWorkKind.values) ButtonSegment(value: k, label: Text(k.label))],
          selected: {_kind},
          showSelectedIcon: false,
          onSelectionChanged: (s) => setState(() => _kind = s.first),
        ),
      label(_kind == NewWorkKind.project ? 'Name' : 'Title'),
      field(_title, switch (_kind) { NewWorkKind.issue => 'What needs doing', NewWorkKind.epic => 'The piece of the project', NewWorkKind.project => 'The project’s name' },
          key: const ValueKey('new-work-title'), autofocus: true),
      if (editing != null) ...[
        label('Description'),
        field(_description, 'What it is, what done looks like', key: const ValueKey('new-work-description'), lines: 4),
        label('Branch'),
        field(_branch, 'feat/…', key: const ValueKey('new-work-branch'), mono: true),
      ] else if (_kind == NewWorkKind.issue) ...[
        label('Description'),
        field(_description, 'What it is, what done looks like', key: const ValueKey('new-work-description'), lines: 3),
        label('Where'),
        pair(
          menu<String>('project', 'Project', _project, [for (final p in b.projects) (p.key, p.name)], (v) {
            _project = v;
            _epic = '';
          }),
          // a fresh key per project, so the epic menu shows that project's epics
          KeyedSubtree(
            key: ValueKey('epics-$_project'),
            child: menu<String>('epic', 'Epic', _epic, [('', 'Inbox · triage files it'), for (final e in epics) (e.key, '${e.key} · ${e.title}')], (v) => _epic = v),
          ),
        ),
        label('Kind and priority'),
        Wrap(
          spacing: 12,
          runSpacing: 10,
          children: [
            SegmentedButton<WorkKind>(
              segments: const [ButtonSegment(value: WorkKind.feat, label: Text('Feature')), ButtonSegment(value: WorkKind.fix, label: Text('Fix')), ButtonSegment(value: WorkKind.chore, label: Text('Chore'))],
              selected: {_issueKind},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() => _issueKind = s.first),
            ),
            SegmentedButton<int>(
              segments: [for (final p in [0, 1, 2, 3]) ButtonSegment(value: p, label: Text('P$p'))],
              selected: {_priority},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() => _priority = s.first),
            ),
          ],
        ),
        label('Who and when'),
        pair(
          menu<String>('assignee', 'Assignee', _assignee, [
            ('unassigned', 'Nobody yet'),
            for (final (i, p) in b.people.indexed) (p, i == 0 ? '$p (you)' : p),
            for (final a in b.agents) (a, '$a · agent'),
          ], (v) => _assignee = v),
          inbox
              ? Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: Text('The inbox holds it until it is filed under an epic.', style: workSans(12.5, color: LivePalette.muted)))
              : SegmentedButton<WorkStatus>(
                  segments: const [ButtonSegment(value: WorkStatus.backlog, label: Text('Backlog')), ButtonSegment(value: WorkStatus.todo, label: Text('Todo'))],
                  selected: {_status == WorkStatus.backlog ? WorkStatus.backlog : WorkStatus.todo},
                  showSelectedIcon: false,
                  onSelectionChanged: (s) => setState(() => _status = s.first),
                ),
        ),
        if (_assignee == 'builder' && !inbox && b.sample)
          Padding(padding: const EdgeInsets.only(top: 8), child: Text('The builder starts on it as soon as it is filed.', style: workSans(12.5, color: LivePalette.muted))),
        label('Links'),
        field(_links, 'Canvases, pull requests, docs · one per line', key: const ValueKey('new-work-links'), lines: 2, error: _linkError, mono: true),
      ] else if (_kind == NewWorkKind.epic) ...[
        label('Where and who'),
        pair(
          menu<String>('project', 'Project', _project, [for (final p in b.projects) (p.key, p.name)], (v) => _project = v),
          menu<String>('team', 'Team', _team, [for (final t in b.teams) (t.key, t.label)], (v) => _team = v),
        ),
        label('Target'),
        field(_target, 'Oct 30', key: const ValueKey('new-work-target')),
      ],
    ];

    return Material(
      type: MaterialType.transparency,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(28, 22, 12, 4),
            child: Row(
              children: [
                Expanded(child: Text(editing != null ? 'Edit #${editing.id}' : 'New ${_kind.label.toLowerCase()}', style: workSerif(28, height: 1.2))),
                IconButton(tooltip: 'Close', onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close)),
              ],
            ),
          ),
          if (b.sample)
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 0, 28, 4),
              child: Text('The sample board: what you make here stays in this tab.', style: workSans(12.5, color: LivePalette.muted)),
            ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(28, 10, 28, 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: body),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(28, 8, 24, 20),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              spacing: 8,
              children: [
                TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
                FilledButton(
                  key: const ValueKey('new-work-create'),
                  style: FilledButton.styleFrom(backgroundColor: LivePalette.ink, foregroundColor: LivePalette.white, minimumSize: const Size(0, 44)),
                  onPressed: _ready ? _submit : null,
                  child: Text(_verb),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
