import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/estate_theme.dart';
import '../console_state.dart';
import '../model/deploy_form.dart';
import '../model/estate_data.dart';
import '../model/work.dart';

String _scopeOf(ConsoleState state) => switch (state.view) {
      ConsoleView.estate => state.selected.name,
      ConsoleView.platform => state.pteam ?? state.psel,
      ConsoleView.agents => state.asel,
      ConsoleView.models => state.msel,
      ConsoleView.work => 'the board',
      ConsoleView.schedules => 'the schedules',
      ConsoleView.delivery => 'delivery',
      ConsoleView.data => 'the lake',
    };

/// The composer panel: say what should change; it writes the code and opens
/// a pull request. 590×500, PAPER, 1.5 ink border, r14.
class ComposerPanel extends StatefulWidget {
  const ComposerPanel({super.key});

  @override
  State<ComposerPanel> createState() => _ComposerPanelState();
}

class _ComposerPanelState extends State<ComposerPanel> {
  final TextEditingController _input = TextEditingController();
  final List<(bool, String, Change?, ChatDeployDraft?)> _thread = [];

  /// "deploy …", "install …", "set up …": a service to deploy, which chat drafts as a blueprint.
  static final RegExp deployIntent = RegExp(r'^(please\s+)?(deploy|install|set up|stand up|spin up|host|run)\b');

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _send([String? text]) {
    final ConsoleState state = ConsoleScope2.of(context);
    final String t = (text ?? _input.text).trim();
    if (t.isEmpty) return;
    _input.clear();
    final String lower = t.toLowerCase();
    String reply;
    Change? change;
    final bool live = EstateData.isLive;
    const String notYet = 'Not wired for the live estate yet: pull requests and stops arrive with the operator. Reads work; writes wait.';
    // on Work the composer is one more way to tell the board: the same words, the same thread
    if (state.view == ConsoleView.work) {
      final WorkOutcome o = state.tellBoard(t);
      setState(() {
        _thread.add((true, o.echo ?? t, null, null));
        _thread.add((false, o.reply, null, null));
      });
      return;
    }
    if (live && deployIntent.hasMatch(lower)) {
      final ChatDeployDraft draft = state.draftDeploy(t);
      setState(() {
        _thread.add((true, t, null, null));
        _thread.add((false, 'I’m drafting it as a blueprint, the same one the form fills. Nothing is proposed until you open the pull request from the form.', null, draft));
      });
      return;
    }
    if (live && (lower.startsWith('stop ') || RegExp(r'\badd\b.*\bto\b|grant|allow|block|scale|cap|require|shift|raise|route|pin|upgrade|bring|move|let|restart|delete|roll back|deploy|merge').hasMatch(lower))) {
      reply = notYet;
    } else if (RegExp(r'\breach\b|talk to|connect to').hasMatch(lower)) {
      final ServiceNode from = EstateData.nodes.firstWhere((n) => lower.contains(n.name), orElse: () => state.selected);
      final ServiceNode to = EstateData.nodes.lastWhere((n) => lower.contains(n.name) && n.id != from.id, orElse: () => EstateData.node('db'));
      final (ok, reason) = EstateData.reach(from.id, to.id);
      reply = '${ok ? 'Yes' : 'No'}. $reason I drew the path on the map.';
      state.pickView(ConsoleView.estate);
      state.select(from.id);
      state.setReachTo(to.id);
      state.setTab(EstateTab.reach);
    } else if (lower.contains('postmortem')) {
      reply = 'Drafted from last night’s timeline, logs and changes. It opens as markdown for you to edit.';
      state.openPostmortem();
    } else if (lower.startsWith('stop ')) {
      final String who = t.substring(5).trim();
      state.stopAgent(who);
      reply = 'Stopped $who. That one does not wait for a pull request: stops are immediate and written to the audit log. Resume it from its panel.';
    } else if (RegExp(r'\badd\b.*\bto\b|grant|allow|block|scale|cap|require|shift|raise|route|pin|upgrade|bring|move|let').hasMatch(lower)) {
      final bool blocked = RegExp(r'allow').hasMatch(lower) && RegExp(r'from (\*|any|the internet|0\.0\.0\.0/0)').hasMatch(lower);
      final int approvers = RegExp(r'owner|admin|onto a golden path').hasMatch(lower) ? 2 : RegExp(r'scale|non-priv|reader on dev').hasMatch(lower) ? 0 : 1;
      change = Change(
        pr: state.nextPr,
        title: t[0].toUpperCase() + t.substring(1),
        status: blocked ? ChangeStatus.blocked : approvers == 0 ? ChangeStatus.deployingDev : ChangeStatus.awaiting,
        approvedN: 0,
        approvers: approvers,
        files: 1,
        add: 6,
        del: 0,
        by: 'composer for you',
        checks: [('terraform plan', true, null), ('plan: 1 to add, 0 to destroy', true, null), if (blocked) ('policy no-public-ingress', false, 'source is the whole internet')],
        why: blocked ? 'Blocked by policy. Narrow the source to open it.' : approvers == 2 ? 'Privileged change: two approvers.' : approvers == 1 ? 'One approver, then dev before prod.' : 'Auto-approved by policy.',
        stages: approvers == 0 ? const [Stage('DEV', 0.1, '10%'), Stage('PROD', 0, 'waiting')] : const [Stage('DEV', 0, 'waiting'), Stage('PROD', 0, 'waiting')],
        blocked: blocked,
      );
      reply = blocked
          ? 'I wrote it, but policy blocks it: the source is the whole internet. Narrow it and I’ll update the PR.'
          : approvers == 0
              ? 'I wrote the change and opened a pull request. Policy allows it, so it’s already deploying to dev.'
              : 'I wrote the change and opened a pull request. It needs $approvers approval${approvers == 1 ? '' : 's'} before it merges.';
      state.addChange(change);
    } else {
      reply = 'I can’t do that one yet. In this demo I understand: add a user to a group, grant a role, open or block a port, and scale a service.';
    }
    setState(() {
      _thread.add((true, t, null, null));
      _thread.add((false, reply, change, null));
    });
  }

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final EstateColors colors = context.estate;
    final TextTheme text = Theme.of(context).textTheme;
    final String scope = _scopeOf(state);
    final List<String> suggestions = EstateData.suggestions[state.view.name] ?? const [];
    return Semantics(
      label: 'Composer',
      container: true,
      child: Material(
        color: colors.ground,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(EstateShape.card), side: BorderSide(color: scheme.onSurface, width: 1.5)),
        elevation: 8,
        shadowColor: Colors.black45,
        surfaceTintColor: Colors.transparent,
        child: SizedBox(
          width: 590,
          height: 500,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  spacing: 8,
                  children: [
                    Text('✦', style: TextStyle(fontSize: 14, color: EstateTokens.accents['ember'])),
                    Text('COMPOSER', style: text.labelSmall),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(border: Border.all(color: colors.border), borderRadius: BorderRadius.circular(EstateShape.tag)),
                      child: Text('@$scope', style: GoogleFonts.ibmPlexMono(fontSize: 10.5)),
                    ),
                    const Spacer(),
                    OutlinedButton(onPressed: state.closeComposer, style: OutlinedButton.styleFrom(side: BorderSide(color: colors.border), minimumSize: const Size(0, 30)), child: Semantics(label: 'Minimise composer', child: const Text('Minimise'))),
                  ],
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: _thread.isEmpty
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Say what should change. I write the code, open a pull request, and it goes through review and the pipeline like any other change.', style: GoogleFonts.newsreader(fontSize: 18, height: 1.3, color: scheme.onSurface)),
                            const SizedBox(height: 14),
                            Text('TRY', style: text.labelSmall),
                            const SizedBox(height: 6),
                            for (final s in suggestions)
                              Align(
                                alignment: Alignment.centerLeft,
                                child: OutlinedButton(onPressed: () => _send(s), style: OutlinedButton.styleFrom(side: BorderSide(color: colors.border), minimumSize: const Size(0, 34), textStyle: const TextStyle(fontSize: 12.5)), child: Text(s)),
                              ),
                          ],
                        )
                      : ListView(
                          children: [
                            for (final (you, msg, change, draft) in _thread)
                              Align(
                                alignment: you ? Alignment.centerRight : Alignment.centerLeft,
                                child: Container(
                                  margin: const EdgeInsets.symmetric(vertical: 4),
                                  padding: you ? const EdgeInsets.symmetric(horizontal: 10, vertical: 6) : EdgeInsets.zero,
                                  constraints: const BoxConstraints(maxWidth: 440),
                                  decoration: you ? BoxDecoration(color: colors.quiet, borderRadius: BorderRadius.circular(EstateShape.card)) : null,
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(msg, style: const TextStyle(fontSize: 13, height: 1.4)),
                                      if (change != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text('${change.id} · ${change.statusWord}', style: GoogleFonts.ibmPlexMono(fontSize: 10, color: EstateTokens.accents['ember']))),
                                      if (draft != null) _DraftCard(draft),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                ),
                const SizedBox(height: 8),
                Row(
                  spacing: 8,
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 38,
                        child: Semantics(
                          label: 'Tell the estate what to change',
                          child: TextField(
                            controller: _input,
                            onSubmitted: (_) => _send(),
                            style: const TextStyle(fontSize: 13),
                            decoration: const InputDecoration(hintText: 'e.g. allow 443 from branch-b to the app subnet', isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 9)),
                          ),
                        ),
                      ),
                    ),
                    FilledButton(onPressed: _send, style: FilledButton.styleFrom(backgroundColor: scheme.onSurface, foregroundColor: scheme.surface, minimumSize: const Size(0, 38)), child: const Text('Send')),
                  ],
                ),
                const SizedBox(height: 6),
                Text(EstateData.isLive ? 'LIVE · "DEPLOY …" DRAFTS A SERVICE FOR THE FORM · NOTHING APPLIES OUTSIDE THE PIPELINE' : 'SIMULATED · UNDERSTANDS USERS, ROLES, NETWORK RULES AND SCALING · NOTHING APPLIES OUTSIDE THE PIPELINE', style: GoogleFonts.ibmPlexMono(fontSize: 9, letterSpacing: 0.8, color: colors.mutedInk)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Chat's draft of a deploy: what it would run, where, what the model assumed, and the dry run's
/// verdict; "Open in form" fills the deploy form with it.
class _DraftCard extends StatelessWidget {
  const _DraftCard(this.draft);
  final ChatDeployDraft draft;

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final EstateColors colors = context.estate;
    final TextTheme text = Theme.of(context).textTheme;
    final TextStyle mono = GoogleFonts.ibmPlexMono(fontSize: 10.5, color: scheme.onSurface);
    if (draft.pending) return Padding(padding: const EdgeInsets.only(top: 6), child: Text('DRAFTING…', style: text.labelSmall));
    if (draft.error != null) return Padding(padding: const EdgeInsets.only(top: 6), child: Text('Not drafted: ${draft.error}', style: TextStyle(fontSize: 12, color: scheme.primary)));
    final Map<String, dynamic> bp = draft.blueprint!;
    final Map ns = bp['namespace'] as Map? ?? const {}, s = bp['service'] as Map? ?? const {}, reach = bp['reach'] as Map? ?? const {};
    final DeployPlan? plan = draft.plan;
    return Container(
      key: ValueKey('chat-draft:${draft.ref}'),
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: colors.paper, border: Border.all(color: colors.border), borderRadius: BorderRadius.circular(EstateShape.control)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 2,
        children: [
          Text('DEPLOY ${draft.ref}${ns['create'] == true ? ' · NEW NAMESPACE' : ''}', style: text.labelSmall),
          Text('${s['image']}', style: mono),
          Text(reach['kind'] == 'lan' ? 'http://${s['name']}.home on the house LAN' : '${s['name']}.${ns['name']}.svc.cluster.local, inside the cluster', style: TextStyle(fontSize: 11.5, color: colors.mutedInk)),
          for (final line in [...draft.assumptions, ...draft.notes]) Text('· $line', style: TextStyle(fontSize: 11.5, color: colors.mutedInk)),
          if (plan != null && plan.refused) ...[
            Padding(padding: const EdgeInsets.only(top: 4), child: Text('CAN\'T DEPLOY THIS HERE', style: text.labelSmall!.copyWith(color: scheme.primary))),
            for (final r in plan.refusals) Text('${r.code.replaceAll('_', ' ').toLowerCase()} · ${r.detail}', style: TextStyle(fontSize: 11.5, color: scheme.onSurface)),
          ] else if (plan != null)
            Text('${plan.files.length} files · risk ${plan.risk} · ${plan.summary}', style: TextStyle(fontSize: 11.5, color: colors.mutedInk)),
          const SizedBox(height: 4),
          FilledButton.tonal(onPressed: () => state.openChatDraft(draft), style: FilledButton.styleFrom(minimumSize: const Size(0, 32)), child: const Text('Open in form')),
        ],
      ),
    );
  }
}
