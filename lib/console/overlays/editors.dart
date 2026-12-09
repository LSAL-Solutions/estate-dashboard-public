import 'package:flutter/rendering.dart' show SelectedContent;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/estate_theme.dart';
import '../changes_tray.dart';
import '../console_state.dart';
import '../model/estate_data.dart';

/// The code view: the diff behind a pull request, with the card beside it.
class CodeView extends StatelessWidget {
  const CodeView({super.key, required this.change});
  final Change change;

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final EstateColors colors = context.estate;
    final String slug = change.title.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-');
    int oldLine = 12, newLine = 12;
    return _Overlay(
      label: 'Code for ${change.title}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            spacing: 10,
            children: [
              Expanded(child: Text(change.title, style: GoogleFonts.newsreader(fontSize: 19, fontWeight: FontWeight.w500, color: scheme.onSurface))),
              Text('${change.id} · infra-live · estate/${slug.length > 36 ? slug.substring(0, 36) : slug}', style: GoogleFonts.ibmPlexMono(fontSize: 10, color: colors.mutedInk)),
              TextButton(onPressed: () => state.showToast('Opened ${change.id} in GitHub (simulated)'), child: const Text('Open in GitHub ↗')),
              OutlinedButton(onPressed: () => state.viewCode(null), style: OutlinedButton.styleFrom(side: BorderSide(color: colors.border)), child: const Text('Close')),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            color: colors.quiet,
            child: Text(change.file, style: GoogleFonts.ibmPlexMono(fontSize: 10.5)),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: ListView(
                    children: [
                      for (final (sign, text) in change.code)
                        Builder(builder: (context) {
                          final String o = sign == '+' ? '' : '${oldLine++}';
                          final String n = sign == '-' ? '' : '${newLine++}';
                          return Container(
                            color: switch (sign) { '+' => const Color(0xFFE9EFE6), '-' => const Color(0xFFF6E2DC), _ => null },
                            child: Row(
                              children: [
                                SizedBox(width: 38, child: Text(o, style: GoogleFonts.ibmPlexMono(fontSize: 12, height: 1.7, color: colors.mutedInk))),
                                SizedBox(width: 38, child: Text(n, style: GoogleFonts.ibmPlexMono(fontSize: 12, height: 1.7, color: colors.mutedInk))),
                                SizedBox(width: 16, child: Text(sign, style: GoogleFonts.ibmPlexMono(fontSize: 12, height: 1.7))),
                                Expanded(child: Text(text, style: GoogleFonts.ibmPlexMono(fontSize: 12, height: 1.7))),
                              ],
                            ),
                          );
                        }),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                SizedBox(width: 340, child: ChangeCard(change: change, compact: true)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The policy editor: Rego, a replay against last week, a PR with 2 approvers.
class PolicyEditor extends StatefulWidget {
  const PolicyEditor({super.key, required this.policy});
  final Policy policy;

  @override
  State<PolicyEditor> createState() => _PolicyEditorState();
}

class _PolicyEditorState extends State<PolicyEditor> {
  late final TextEditingController _text = TextEditingController(text: widget.policy.rego.join('\n'));
  String _status = EstateData.isLive ? 'Read from the cluster. The replay and the pull request arrive with the operator.' : 'Edit the rule, then replay it against last week before opening a PR.';
  bool _changed = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final EstateColors colors = context.estate;
    final TextTheme text = Theme.of(context).textTheme;
    final int now = widget.policy.decisions.length;
    return _Overlay(
      label: 'Policy editor',
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 16,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(widget.policy.title, style: GoogleFonts.newsreader(fontSize: 21, fontWeight: FontWeight.w500, color: scheme.onSurface))),
                    OutlinedButton(onPressed: () => state.openPolicy(null), style: OutlinedButton.styleFrom(side: BorderSide(color: colors.border)), child: const Text('Close')),
                  ],
                ),
                Text(widget.policy.kind == 'rego' ? 'POLICY AS CODE · REGO · policies/${widget.policy.name}.rego' : widget.policy.kind == 'NetworkPolicy' ? 'POLICY IN FORCE · NETWORKPOLICY · quantlay-infra/k8s' : 'HOUSE LAW · PROSE UNTIL OPA OR KYVERNO', style: text.labelSmall),
                Expanded(
                  child: TextField(
                    controller: _text,
                    maxLines: null,
                    expands: true,
                    onChanged: (_) => setState(() => _changed = true),
                    style: GoogleFonts.ibmPlexMono(fontSize: 12.5, height: 1.6),
                    decoration: const InputDecoration(alignLabelWithHint: true),
                  ),
                ),
                Row(
                  spacing: 8,
                  children: [
                    // The replay and the pull request are the board's; live, policy changes arrive with the operator.
                    OutlinedButton(
                      onPressed: EstateData.isLive ? null : () => setState(() => _status = _changed ? 'Replayed against the last 7 days: would have stopped ${now + 2} changes (now $now). Simulated.' : 'No difference: the same $now changes would be stopped.'),
                      style: OutlinedButton.styleFrom(side: BorderSide(color: colors.border)),
                      child: const Text('Replay last 7 days'),
                    ),
                    FilledButton(
                      onPressed: _changed && !EstateData.isLive
                          ? () => state.addChange(Change(pr: state.nextPr, title: 'Update policy ${widget.policy.name}', status: ChangeStatus.awaiting, approvedN: 0, approvers: 2, files: 1, add: 3, del: 1, by: 'you', checks: const [('opa test', true, null), ('replay: 7 days', true, null)], why: 'Policy change: two approvers, a day in dry-run (dev) before it enforces (prod).', stages: const [Stage('DEV', 0, 'waiting'), Stage('PROD', 0, 'waiting')], file: 'policies/${widget.policy.name}.rego'))
                          : null,
                      style: FilledButton.styleFrom(backgroundColor: scheme.onSurface, foregroundColor: scheme.surface),
                      child: const Text('Open pull request · 2 approvers'),
                    ),
                  ],
                ),
                Text(_status, style: TextStyle(fontSize: 11.5, color: colors.mutedInk)),
              ],
            ),
          ),
          SizedBox(
            width: 300,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [
                Text('DECISIONS THIS WEEK', style: text.labelSmall),
                if (widget.policy.decisions.isEmpty) Text('${widget.policy.status}.', style: TextStyle(fontSize: 12, color: colors.mutedInk)),
                for (final d in widget.policy.decisions) Text(d, style: TextStyle(fontSize: 12, color: scheme.primary)),
                const SizedBox(height: 8),
                Text('Policy changes affect every future change, so they need two approvers and run in dry-run mode for a day before they enforce.', style: TextStyle(fontSize: 11.5, height: 1.45, color: colors.mutedInk)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The postmortem draft, as markdown.
class PostmortemDraft extends StatefulWidget {
  const PostmortemDraft({super.key});

  @override
  State<PostmortemDraft> createState() => _PostmortemDraftState();
}

class _PostmortemDraftState extends State<PostmortemDraft> {
  bool _copied = false;

  String get _markdown {
    final List<String> timeline = [
      for (final d in EstateData.deploys) 'T+${d.at.toString().padLeft(3, '0')}  Deploy: ${d.text}',
      for (final (at, text, _) in EstateData.events) 'T+${at.toString().padLeft(3, '0')}  $text',
    ]..sort();
    return [
      '# Incident #231 · api-svc shed 429s',
      '**Severity** SEV 2 · **Owner** api · **On call** M. Chen',
      '',
      '## Summary',
      'A partner retried without backoff and flooded gate G2. api-svc queued, shed 429s, and sql-prod backed up until its breaker opened. Recovered after scaling to 5 instances.',
      '',
      '## Impact',
      'About 41k requests shed; p99 above 400 ms for about 60 minutes. No data loss.',
      '',
      '## Timeline',
      ...timeline,
      '',
      '## Contributing factors',
      '1. Partner client retried without backoff.',
      '2. api-svc v3.2 halved the connection pool (64 → 32) one minute before resets began on pod 3.',
      '',
      '## Actions',
      '1. Restore pool size to 64 (PR to open).',
      '2. Per-partner rate limit at G2.',
      '3. Alert on queue depth, not only error rate.',
      '',
      '_Drafted from the timeline, logs and changes. Edit before sharing._',
    ].join('\n');
  }

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final EstateColors colors = context.estate;
    return _Overlay(
      label: 'Postmortem draft',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            spacing: 8,
            children: [
              Expanded(child: Text('POSTMORTEM DRAFT · MARKDOWN', style: Theme.of(context).textTheme.labelSmall)),
              OutlinedButton(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: _markdown));
                  if (mounted) setState(() => _copied = true);
                },
                style: OutlinedButton.styleFrom(side: BorderSide(color: colors.border)),
                child: Text(_copied ? 'Copied' : 'Copy markdown'),
              ),
              OutlinedButton(onPressed: state.closePostmortem, style: OutlinedButton.styleFrom(side: BorderSide(color: colors.border)), child: const Text('Close')),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(child: SingleChildScrollView(child: SelectableText(_markdown, style: GoogleFonts.ibmPlexMono(fontSize: 12, height: 1.6, color: scheme.onSurface)))),
        ],
      ),
    );
  }
}

/// Logs for the selected service: patterns, most unusual first, and one
/// request hop by hop.
class LogsPanel extends StatelessWidget {
  const LogsPanel({super.key});

  static const List<(String, String, String, int, String, String)> patterns = [
    ('ERR', '{…} shed: queue full, depth {n}', 'api-svc', 12, 'T+081', 'NEW'),
    ('ERR', 'connection reset by redis-api', 'api-svc · pod 3', 7, 'T+082', 'NEW'),
    ('WARN', 'retry {n} for partner {id}', 'gate G2', 214, 'T+080', '×2.3 VS YDAY'),
    ('WARN', 'pool exhausted, waiting {ms} ms', 'api-svc', 38, 'T+071', 'NEW'),
    ('INFO', 'request {id} {ms} ms', 'api-svc', 1402, 'T+033', 'USUAL'),
    ('INFO', 'health ok', 'lb-web', 240, 'T+033', 'USUAL'),
    ('ERR', 'breaker open, failing fast', 'sql-prod', 3, 'T+112', 'NEW'),
  ];

  static const List<(String, int, String)> hops = [('hub-fw', 4, '4 ms'), ('lb-web', 9, '9 ms'), ('web-svc', 38, '38 ms'), ('api-svc', 590, 'ROOT'), ('redis-api', 2, 'ECHO'), ('sql-prod', 0, 'NOT REACHED')];

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final EstateColors colors = context.estate;
    final TextTheme text = Theme.of(context).textTheme;
    final String name = state.selected.name;
    final int from = (state.t - 60).clamp(0, 239);
    // Live: the editor reads pod logs through the ops service; the patterns and hops are the board's.
    if (EstateData.isLive) return const _LiveLogs();
    return Semantics(
      label: 'Logs',
      container: true,
      child: Material(
        color: colors.ground,
        elevation: 0,
        shadowColor: Colors.black38,
        surfaceTintColor: Colors.transparent,
        child: Container(
          decoration: BoxDecoration(border: Border(top: BorderSide(color: scheme.onSurface, width: 2))),
          padding: const EdgeInsets.all(12),
          child: Builder(builder: (context) {
            // the board's two-column layout wants 900 across; narrower (a phone), it scrolls sideways
            final Widget column = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                spacing: 10,
                children: [
                  Text('LOGS · $name', style: GoogleFonts.ibmPlexMono(fontSize: 11, fontWeight: FontWeight.w500, letterSpacing: 1)),
                  Text('T+${from.toString().padLeft(3, '0')} – ${state.timeLabel} · ${state.paused ? 'FROZEN' : 'FOLLOWING'}', style: text.labelSmall),
                  const Spacer(),
                  for (final t in ['+ Upstream', '+ Downstream', 'Show noise', state.paused ? 'Follow' : '● Follow', 'Query'])
                    OutlinedButton(onPressed: () => state.showToast('$t · not wired in this shell'), style: OutlinedButton.styleFrom(minimumSize: const Size(0, 28), side: BorderSide(color: colors.border), textStyle: const TextStyle(fontSize: 11)), child: Text(t)),
                  OutlinedButton(onPressed: state.toggleLogs, style: OutlinedButton.styleFrom(minimumSize: const Size(0, 28), side: BorderSide(color: scheme.onSurface), textStyle: const TextStyle(fontSize: 11)), child: Semantics(label: 'Close logs', child: const Text('Close'))),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                state.selected.alerting ? '$name: “{…} shed: queue full, depth …” ×12, new. First seen T+081, 11 min after “api-svc pool size 64 → 32”; across all zones. $name is the root.' : 'Nothing unusual in this window.',
                style: GoogleFonts.newsreader(fontSize: 16.5, height: 1.35, color: scheme.onSurface),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                children: [
                  for (final (sev, n) in [('■ ERR', 22), ('▲ WARN', 252), ('· INFO', 1642)])
                    Chip(label: Text('$sev $n', style: GoogleFonts.ibmPlexMono(fontSize: 9.5, color: sev.contains('ERR') ? scheme.primary : scheme.onSurface)), visualDensity: VisualDensity.compact),
                  for (final f in ['status=429 ×12', 'target=sql-prod ×9', 'route=/orders ×31', 'zone=3 ×7', 'version=v3.2 ×19'])
                    Chip(label: Text(f, style: GoogleFonts.ibmPlexMono(fontSize: 9.5)), visualDensity: VisualDensity.compact),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 14,
                  children: [
                    Expanded(
                      flex: 3,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              SizedBox(width: 52, child: Text('LEVEL', style: text.labelSmall)),
                              Expanded(child: Text('PATTERN · MOST UNUSUAL FIRST', style: text.labelSmall)),
                              SizedBox(width: 120, child: Text('WHERE', style: text.labelSmall)),
                              SizedBox(width: 40, child: Text('N', style: text.labelSmall)),
                              SizedBox(width: 50, child: Text('FIRST', style: text.labelSmall)),
                              SizedBox(width: 78, child: Text('CHANGE', style: text.labelSmall)),
                            ],
                          ),
                          const Divider(),
                          Expanded(
                            child: ListView(
                              children: [
                                for (final (i, (sev, pattern, where, n, first, badge)) in patterns.indexed)
                                  Container(
                                    padding: const EdgeInsets.symmetric(vertical: 4),
                                    decoration: BoxDecoration(color: i == 0 ? scheme.primary.withValues(alpha: 0.06) : null, border: Border(left: BorderSide(color: i == 0 ? scheme.primary : Colors.transparent, width: 3), bottom: BorderSide(color: colors.quiet))),
                                    child: Row(
                                      children: [
                                        SizedBox(width: 49, child: Text(sev, style: GoogleFonts.ibmPlexMono(fontSize: 9.5, fontWeight: FontWeight.w500, color: sev == 'ERR' ? scheme.primary : colors.mutedInk))),
                                        Expanded(child: Text(pattern, style: GoogleFonts.ibmPlexMono(fontSize: 10.5), overflow: TextOverflow.ellipsis)),
                                        SizedBox(width: 120, child: Text(where, style: GoogleFonts.ibmPlexMono(fontSize: 9.5, color: colors.mutedInk))),
                                        SizedBox(width: 40, child: Text('$n', style: GoogleFonts.ibmPlexMono(fontSize: 10))),
                                        SizedBox(width: 50, child: Text(first, style: GoogleFonts.ibmPlexMono(fontSize: 9.5, color: colors.mutedInk))),
                                        SizedBox(width: 78, child: Text(badge, style: GoogleFonts.ibmPlexMono(fontSize: 8.5, fontWeight: FontWeight.w500, color: badge == 'USUAL' ? colors.mutedInk : scheme.primary))),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      // docked under the map the editor is shorter than this column's rows: it scrolls
                      child: SingleChildScrollView(
                        child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text('■ ERR · $name', style: GoogleFonts.ibmPlexMono(fontSize: 9.5, fontWeight: FontWeight.w500, color: scheme.primary)),
                          const Text('{…} shed: queue full, depth {n}', style: TextStyle(fontSize: 14)),
                          const SizedBox(height: 8),
                          Text('ONE REQUEST, HOP BY HOP', style: text.labelSmall),
                          const SizedBox(height: 4),
                          Semantics(
                            label: 'Trace waterfall with root and echo hops',
                            image: true,
                            child: Column(
                              children: [
                                for (final (hop, ms, tag) in hops)
                                  SizedBox(
                                    height: 22,
                                    child: Row(
                                      children: [
                                        SizedBox(width: 92, child: Text(hop, style: GoogleFonts.ibmPlexMono(fontSize: 9.5))),
                                        Expanded(
                                          child: Align(
                                            alignment: Alignment.centerLeft,
                                            child: FractionallySizedBox(widthFactor: (ms / 600).clamp(0.02, 1), child: Container(height: 8, color: tag == 'ROOT' ? scheme.primary : tag == 'NOT REACHED' ? colors.border : scheme.onSurface)),
                                          ),
                                        ),
                                        SizedBox(width: 76, child: Text(tag, textAlign: TextAlign.right, style: GoogleFonts.ibmPlexMono(fontSize: 8.5, fontWeight: FontWeight.w500, color: tag == 'ROOT' ? scheme.primary : colors.mutedInk))),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text('RAW · LATEST 3', style: text.labelSmall),
                          for (final raw in ['T+092.37 api-svc shed: queue full, depth 1204 · pod 3 · zone 3 · v3.2 · trace ab12cd34', 'T+092.21 api-svc shed: queue full, depth 1188 · pod 3 · zone 3 · v3.2 · trace ab12cd31', 'T+091.98 connection reset by redis-api · pod 3 · zone 3 · v3.2 · trace ab12cd2f'])
                            Text(raw, style: GoogleFonts.ibmPlexMono(fontSize: 9.5, color: colors.mutedInk), overflow: TextOverflow.ellipsis),
                        ],
                      ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Text('1,916 LINES · 7 PATTERNS · NOISE HIDDEN · PATTERNS ARE MESSAGES WITH THEIR VALUES TAKEN OUT · CHANGE IS AGAINST YESTERDAY · LINES ARE SIMULATED', style: text.labelSmall),
            ],
            );
            return LayoutBuilder(builder: (context, box) => box.maxWidth < 640 ? SingleChildScrollView(scrollDirection: Axis.horizontal, child: SizedBox(width: 900, child: column)) : column);
          }),
        ),
      ),
    );
  }
}

class _Overlay extends StatelessWidget {
  const _Overlay({required this.label, required this.child});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final EstateColors colors = context.estate;
    return Semantics(
      label: label,
      container: true,
      child: Material(
        color: colors.paper,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(EstateShape.card), side: BorderSide(color: scheme.onSurface, width: 1.5)),
        elevation: 8,
        shadowColor: Colors.black45,
        surfaceTintColor: Colors.transparent,
        child: Padding(padding: const EdgeInsets.all(14), child: child),
      ),
    );
  }
}

/// One line of a unified diff: its sign, text, and the old/new line numbers; `file` and `hunk`
/// rows carry the headers.
class DiffLine {
  const DiffLine(this.sign, this.text, {this.oldNo, this.newNo});
  final String sign;
  final String text;
  final int? oldNo;
  final int? newNo;

  /// Parse GitHub's unified diff into rows the code view draws.
  static List<DiffLine> parse(String diff) {
    final List<DiffLine> out = [];
    int oldNo = 0, newNo = 0;
    for (final String line in diff.split('\n')) {
      if (line.startsWith('diff --git ')) {
        final int b = line.indexOf(' b/');
        out.add(DiffLine('file', b < 0 ? line.substring(11) : line.substring(b + 3)));
      } else if (line.startsWith('index ') || line.startsWith('--- ') || line.startsWith('+++ ') || line.startsWith('new file') || line.startsWith('deleted file') || line.startsWith('similarity') || line.startsWith('rename ') || line.startsWith('old mode') || line.startsWith('new mode') || line.startsWith('Binary files') || line.startsWith(r'\ No newline')) {
        continue;
      } else if (line.startsWith('@@')) {
        final RegExpMatch? m = RegExp(r'^@@ -(\d+)(?:,\d+)? \+(\d+)(?:,\d+)? @@(.*)$').firstMatch(line);
        oldNo = int.tryParse(m?[1] ?? '') ?? oldNo;
        newNo = int.tryParse(m?[2] ?? '') ?? newNo;
        out.add(DiffLine('hunk', line));
      } else if (line.startsWith('+')) {
        out.add(DiffLine('+', line.substring(1), newNo: newNo++));
      } else if (line.startsWith('-')) {
        out.add(DiffLine('-', line.substring(1), oldNo: oldNo++));
      } else if (line.isNotEmpty || out.isNotEmpty) {
        out.add(DiffLine(' ', line.isEmpty ? '' : line.substring(1), oldNo: oldNo++, newNo: newNo++));
      }
    }
    while (out.isNotEmpty && out.last.sign == ' ' && out.last.text.isEmpty) {
      out.removeLast();
    }
    return out;
  }

  /// `+12 −3` for a parsed diff.
  static String counts(List<DiffLine> lines) => '+${lines.where((l) => l.sign == '+').length} −${lines.where((l) => l.sign == '-').length}';
}

/// The code view behind a live pull request: GitHub's diff, with the card beside it.
class PrCodeView extends StatelessWidget {
  const PrCodeView({super.key, required this.pr});
  final DeliveryPr pr;

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final EstateColors colors = context.estate;
    final String? diff = state.prDiffs[pr.id];
    final List<DiffLine> lines = diff == null ? const [] : DiffLine.parse(diff);
    final int files = lines.where((l) => l.sign == 'file').length;
    return _Overlay(
      label: 'Code for ${pr.title}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            spacing: 10,
            children: [
              Expanded(child: Text(pr.title, style: GoogleFonts.newsreader(fontSize: 19, fontWeight: FontWeight.w500, color: scheme.onSurface))),
              Text('${pr.id}${pr.head == null ? '' : ' · ${pr.head} → ${pr.base}'}${diff == null ? '' : ' · $files file${files == 1 ? '' : 's'} · ${DiffLine.counts(lines)}'}', style: GoogleFonts.ibmPlexMono(fontSize: 10, color: colors.mutedInk)),
              TextButton(onPressed: () => state.openUrl(pr.url, what: pr.id), child: const Text('Open in GitHub ↗')),
              OutlinedButton(onPressed: () => state.viewPrCode(null), style: OutlinedButton.styleFrom(side: BorderSide(color: colors.border)), child: const Text('Close')),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: diff == null
                      ? Text(state.prDiffError ?? 'Reading the diff from GitHub…', style: TextStyle(fontSize: 12.5, color: state.prDiffError == null ? colors.mutedInk : scheme.primary))
                      : lines.isEmpty
                          ? Text('An empty diff.', style: TextStyle(fontSize: 12.5, color: colors.mutedInk))
                          : ListView.builder(
                              itemCount: lines.length,
                              itemBuilder: (context, i) {
                                final DiffLine l = lines[i];
                                if (l.sign == 'file') {
                                  return Container(
                                    margin: EdgeInsets.only(top: i == 0 ? 0 : 10),
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    color: colors.quiet,
                                    child: Text(l.text, style: GoogleFonts.ibmPlexMono(fontSize: 10.5)),
                                  );
                                }
                                if (l.sign == 'hunk') return Text(l.text, style: GoogleFonts.ibmPlexMono(fontSize: 10.5, height: 1.7, color: colors.mutedInk));
                                return Container(
                                  color: switch (l.sign) { '+' => const Color(0xFFE9EFE6), '-' => const Color(0xFFF6E2DC), _ => null },
                                  child: Row(
                                    children: [
                                      SizedBox(width: 38, child: Text(l.oldNo?.toString() ?? '', style: GoogleFonts.ibmPlexMono(fontSize: 12, height: 1.7, color: colors.mutedInk))),
                                      SizedBox(width: 38, child: Text(l.newNo?.toString() ?? '', style: GoogleFonts.ibmPlexMono(fontSize: 12, height: 1.7, color: colors.mutedInk))),
                                      SizedBox(width: 16, child: Text(l.sign, style: GoogleFonts.ibmPlexMono(fontSize: 12, height: 1.7))),
                                      Expanded(child: SelectableText(l.text, style: GoogleFonts.ibmPlexMono(fontSize: 12, height: 1.7))),
                                    ],
                                  ),
                                );
                              },
                            ),
                ),
                const SizedBox(width: 14),
                SizedBox(width: 340, child: PrCard(pr: pr, compact: true)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The live Logs editor: one container of one pod of the selected workload, read through the
/// ops service. A pod menu, container chips, "previous", the tail, Follow (a 5 s re-poll) and
/// timestamps in the header; mono lines newest at the bottom; a summary of the lines that
/// match `error|ERR|WARN|panic|Traceback`; the read's size and time in the footer.
class _LiveLogs extends StatefulWidget {
  const _LiveLogs();

  @override
  State<_LiveLogs> createState() => _LiveLogsState();
}

class _LiveLogsState extends State<_LiveLogs> {
  static final RegExp _matches = RegExp(r'error|ERR|WARN|panic|Traceback');
  final ScrollController _scroll = ScrollController();
  DateTime? _scrolledFor;

  /// What is highlighted now (empty: nothing), and the lines held still while it is: Follow's
  /// next read would otherwise replace the text under the selection.
  String _selected = '';
  List<String>? _held;
  String? _heldFor;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// A selection change can arrive mid-frame (the text under it changed): rebuild after it.
  void _later(VoidCallback change) {
    final SchedulerPhase phase = SchedulerBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.idle || phase == SchedulerPhase.postFrameCallbacks) {
      if (mounted) setState(change);
    } else {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(change);
      });
    }
  }

  void _selectionChanged(SelectedContent? content, ConsoleState state, String key) {
    _selected = content?.plainText ?? '';
    if (_selected.isNotEmpty && _held == null) {
      _later(() {
        _held = List.of(state.logLines);
        _heldFor = key;
      });
    } else if (_selected.isEmpty && _held != null) {
      _later(() => _held = null);
    }
  }

  /// Copy the selection, or every line when nothing is highlighted.
  Future<void> _copy(ConsoleState state, List<String> lines) async {
    final bool part = _selected.isNotEmpty;
    final String text = part ? _selected : lines.join('\n');
    await Clipboard.setData(ClipboardData(text: text));
    final int n = part ? '\n'.allMatches(text.trimRight()).length + 1 : lines.length;
    state.showToast(part ? 'Copied the selection · $n line${n == 1 ? '' : 's'}' : 'Copied all $n line${n == 1 ? '' : 's'}');
  }

  /// Following: every new read lands at the bottom.
  void _autoScroll(ConsoleState state) {
    if (_held != null) return;
    if (!state.logsFollow || state.logsReadAt == null || state.logsReadAt == _scrolledFor) return;
    _scrolledFor = state.logsReadAt;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final EstateColors colors = context.estate;
    final TextTheme text = Theme.of(context).textTheme;
    final ServiceNode n = state.selected;
    final Workload? w = n.workload;
    final WorkloadDetail? d = state.detail;
    final List<PodRow> pods = d?.pods ?? const [];
    final String? pod = state.logsPodName;
    final PodRow? row = state.logsPodRow;
    final List<String> containers = row?.containerNames ?? [?w?.container];
    final String? container = state.logsContainerName;
    // another pod, container or log drops what was held for the old one
    final String key = '$pod|$container|${state.logsPrevious}';
    if (_held != null && _heldFor != key) {
      _held = null;
      _selected = '';
    }
    final List<String> lines = _held ?? state.logLines;
    final int matches = lines.where(_matches.hasMatch).length;
    final TextStyle chip = GoogleFonts.ibmPlexMono(fontSize: 9.5);
    _autoScroll(state);
    return Semantics(
      label: 'Logs',
      container: true,
      child: Material(
        color: colors.ground,
        elevation: 0,
        shadowColor: Colors.black38,
        surfaceTintColor: Colors.transparent,
        child: Container(
          decoration: BoxDecoration(border: Border(top: BorderSide(color: scheme.onSurface, width: 2))),
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LayoutBuilder(builder: (context, box) {
                final Widget title = Text('LOGS · ${w == null ? n.name : '${w.namespace}/${w.name}'} · ${pod ?? '—'}', style: GoogleFonts.ibmPlexMono(fontSize: 11, fontWeight: FontWeight.w500, letterSpacing: 1), overflow: TextOverflow.ellipsis);
                final Widget status = Text(state.logsFollow ? '● FOLLOWING · EVERY 5 S' : 'FROZEN', style: text.labelSmall);
                final Widget again = OutlinedButton(onPressed: state.logsLoading ? null : state.loadLogs, style: OutlinedButton.styleFrom(minimumSize: const Size(0, 28), side: BorderSide(color: colors.border), textStyle: const TextStyle(fontSize: 11)), child: Text(state.logsLoading ? 'Reading…' : 'Read again'));
                // the highlighted lines, or all of them; Ctrl/Cmd+C and the right-click menu copy a highlight too
                final Widget copy = OutlinedButton.icon(
                  onPressed: lines.isEmpty ? null : () => _copy(state, lines),
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 28), side: BorderSide(color: colors.border), textStyle: const TextStyle(fontSize: 11)),
                  icon: const Icon(Icons.content_copy, size: 14),
                  label: Text(_selected.isNotEmpty ? 'Copy selection' : 'Copy all'),
                );
                final Widget close = OutlinedButton(onPressed: state.toggleLogs, style: OutlinedButton.styleFrom(minimumSize: const Size(0, 28), side: BorderSide(color: scheme.onSurface), textStyle: const TextStyle(fontSize: 11)), child: Semantics(label: 'Close logs', child: const Text('Close')));
                // narrow (a phone): the title and Close on one line, the rest wrapping under them
                if (box.maxWidth < 640) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 6,
                    children: [
                      Row(spacing: 10, children: [Expanded(child: title), close]),
                      Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [status, again, copy]),
                    ],
                  );
                }
                return Row(spacing: 10, children: [Expanded(child: title), status, again, copy, close]);
              }),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (pods.isEmpty)
                    Text(w == null ? 'Nothing managed runs behind ${n.name}.' : d == null ? (state.detailError ?? 'Reading pods…') : 'No pods behind ${w.name}.', style: TextStyle(fontSize: 11.5, color: colors.mutedInk))
                  else
                    DropdownMenu<String>(
                      key: ValueKey('pod ${pods.map((p) => p.name).join(',')} $pod'),
                      width: 300,
                      initialSelection: pod,
                      requestFocusOnTap: false,
                      textStyle: GoogleFonts.ibmPlexMono(fontSize: 10.5),
                      inputDecorationTheme: const InputDecorationTheme(isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 4), constraints: BoxConstraints.tightFor(height: 30)),
                      dropdownMenuEntries: [for (final p in pods) DropdownMenuEntry(value: p.name, label: '${p.name}${p.bad ? ' · not ready' : ''}${p.restarts > 0 ? ' · ${p.restarts} restarts' : ''}', style: MenuItemButton.styleFrom(textStyle: GoogleFonts.ibmPlexMono(fontSize: 10.5)))],
                      onSelected: (v) => v == null ? null : state.setLogsPod(v),
                    ),
                  for (final c in containers)
                    ChoiceChip(label: Text(c, style: chip), selected: c == container, visualDensity: VisualDensity.compact, onSelected: (_) => state.setLogsContainer(c)),
                  FilterChip(label: Text('previous', style: chip), selected: state.logsPrevious, visualDensity: VisualDensity.compact, onSelected: state.setLogsPrevious, tooltip: 'The last terminated container’s log'),
                  SegmentedButton<int>(
                    segments: [for (final t in ConsoleState.logsTails) ButtonSegment(value: t, label: Text('$t', style: chip))],
                    selected: {state.logsTail},
                    showSelectedIcon: false,
                    style: ButtonStyle(visualDensity: VisualDensity.compact, tapTargetSize: MaterialTapTargetSize.shrinkWrap, padding: WidgetStateProperty.all(const EdgeInsets.symmetric(horizontal: 8))),
                    onSelectionChanged: (s) => state.setLogsTail(s.first),
                  ),
                  FilterChip(label: Text('Follow', style: chip), selected: state.logsFollow, visualDensity: VisualDensity.compact, onSelected: state.setLogsFollow, tooltip: 'Read again every 5 s'),
                  FilterChip(label: Text('timestamps', style: chip), selected: state.logsTimestamps, visualDensity: VisualDensity.compact, onSelected: state.setLogsTimestamps),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                state.logsError != null
                    ? state.logsError!
                    : state.logsReadAt == null
                        ? (pod == null ? 'Pick a pod to read its log.' : 'Reading ${container ?? 'the container'} on $pod…')
                        : matches == 0
                            ? 'No line matches error · ERR · WARN · panic · Traceback.'
                            : '$matches of ${state.logLines.length} lines match error · ERR · WARN · panic · Traceback.',
                style: GoogleFonts.newsreader(fontSize: 16.5, height: 1.35, color: state.logsError != null || matches > 0 ? scheme.primary : scheme.onSurface),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 8),
              Expanded(
                child: Container(
                  decoration: BoxDecoration(color: colors.paper, border: Border.all(color: colors.quiet)),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  // one selectable text: a drag highlights across lines (the view scrolls with it)
                  // and a copy keeps the line breaks
                  child: lines.isEmpty
                      ? Text(state.logsReadAt == null ? '' : 'The log is empty.', style: TextStyle(fontSize: 11.5, color: colors.mutedInk))
                      : SelectionArea(
                          onSelectionChanged: (content) => _selectionChanged(content, state, key),
                          child: SingleChildScrollView(
                            controller: _scroll,
                            child: Text.rich(
                              TextSpan(
                                children: [
                                  for (final (i, line) in lines.indexed)
                                    TextSpan(text: i == lines.length - 1 ? line : '$line\n', style: GoogleFonts.ibmPlexMono(fontSize: 10.5, height: 1.5, color: _matches.hasMatch(line) ? scheme.primary : scheme.onSurface)),
                                ],
                              ),
                            ),
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${lines.length} LINES · ${state.logsBytes} B · TAIL ${state.logsTail} · READ ${clockWords(state.logsReadAt == null ? null : state.logsReadAt!.millisecondsSinceEpoch / 1000, seconds: true)}${state.logsTruncated ? ' · TRUNCATED AT 1 MB' : ''}${state.logsPrevious ? ' · PREVIOUS CONTAINER' : ''}${state.logsLoading ? ' · READING' : ''}${_held != null ? ' · HELD WHILE YOU SELECT' : ''}',
                style: text.labelSmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
