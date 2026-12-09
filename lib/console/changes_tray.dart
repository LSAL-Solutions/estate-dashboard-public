import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/estate_theme.dart';
import 'console_state.dart';
import 'model/estate_data.dart';
import 'panels/panel_widgets.dart';

/// The Changes tray: every change is a pull request. Docked under the
/// Changes button, 420 px wide, at most 620 tall, newest first.
///
/// Live, the cards are the pull requests GitHub lists for the house repos, with the stages
/// PR → LAB → PROD from the Flux Kustomizations, links to GitHub (a new tab; the copy icon puts
/// the link on the clipboard), the real diff behind "View code", and the promotion of
/// `development → main`.
class ChangesTray extends StatelessWidget {
  const ChangesTray({super.key});

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final TextTheme text = Theme.of(context).textTheme;
    final EstateColors colors = context.estate;
    return Semantics(
      label: 'Changes',
      container: true,
      child: Material(
        color: colors.ground,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(EstateShape.card), side: BorderSide(color: colors.border)),
        elevation: 4,
        shadowColor: Colors.black38,
        surfaceTintColor: Colors.transparent,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 620),
          child: SizedBox(
            width: 420,
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.all(10),
              children: state.isLive
                  ? _live(context, state)
                  : [
                      Text('CHANGES · EVERY ONE IS A PULL REQUEST', style: text.labelSmall),
                      const SizedBox(height: 8),
                      if (state.changes.isEmpty)
                        Text('No changes yet. Use + New or the composer.', style: text.bodyMedium!.copyWith(color: colors.mutedInk))
                      else
                        for (final c in state.changes) ...[ChangeCard(change: c), const SizedBox(height: 8)],
                    ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _live(BuildContext context, ConsoleState state) {
    final TextTheme text = Theme.of(context).textTheme;
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final EstateColors colors = context.estate;
    final Estate e = EstateData.current;
    final List<DeliveryPr> prs = e.prs;
    final bool writer = state.writerEmail != null;
    final TextStyle mono = GoogleFonts.ibmPlexMono(fontSize: 9.5, color: colors.mutedInk);
    final List<Ask> waiting = [for (final a in e.asks) if (a.pending && !state.decidedAsks.containsKey(a.id)) a];
    return [
      if (waiting.isNotEmpty) ...[
        Text('WAITING ON YOU · ${waiting.length} ASK${waiting.length == 1 ? '' : 'S'}', style: text.labelSmall!.copyWith(color: scheme.primary)),
        const SizedBox(height: 6),
        for (final a in waiting) ...[_AskRow(ask: a, writer: writer), const SizedBox(height: 8)],
      ],
      Text('CHANGES · PULL REQUESTS ON GITHUB · FLUX APPLIES ON MERGE', style: text.labelSmall),
      const SizedBox(height: 4),
      Text(
        e.deliveryError != null ? 'GitHub not read · ${e.deliveryError}' : 'READ ${clockWords(e.deliveryReadAt == null ? null : num.tryParse(e.deliveryReadAt!) ?? e.deliveryReadAt)} · ${prs.length} PULL REQUEST${prs.length == 1 ? '' : 'S'} · ${e.kustomizations.where((k) => k.deploying).length} RECONCILING',
        style: GoogleFonts.ibmPlexMono(fontSize: 9.5, color: e.deliveryError != null ? scheme.primary : colors.mutedInk),
      ),
      const SizedBox(height: 8),
      Row(
        spacing: 8,
        children: [
          Expanded(child: InkButton(state.promoting ? 'Opening…' : 'Promote development → main', minHeight: 30, onPressed: writer && !state.promoting ? () => state.promote() : null)),
          Expanded(child: Text(writer ? 'Opens a pull request on the infra repo; prod applies on merge.' : 'Sign in through Cloudflare Access to promote.', style: TextStyle(fontSize: 10.5, color: writer ? colors.mutedInk : scheme.primary))),
        ],
      ),
      const SizedBox(height: 8),
      if (prs.isEmpty)
        Text('No open pull requests on the house repos.', style: text.bodyMedium!.copyWith(color: colors.mutedInk))
      else
        for (final pr in prs) ...[PrCard(pr: pr), const SizedBox(height: 8)],
      if (e.kustomizations.isNotEmpty) ...[
        PanelCaption('FLUX · ${e.kustomizations.length} KUSTOMIZATION${e.kustomizations.length == 1 ? '' : 'S'}', top: 4),
        for (final k in e.kustomizations)
          Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: Row(
              children: [
                Expanded(child: Text('${k.namespace == null ? '' : '${k.namespace}/'}${k.name} · ${k.shortRevision}', style: GoogleFonts.ibmPlexMono(fontSize: 10, color: scheme.onSurface), overflow: TextOverflow.ellipsis)),
                Text(k.statusWord, style: GoogleFonts.ibmPlexMono(fontSize: 9, fontWeight: FontWeight.w500, color: k.deploying ? scheme.primary : colors.mutedInk)),
              ],
            ),
          ),
        for (final k in e.kustomizations)
          if (k.deploying && k.message.isNotEmpty) Text('${k.name}: ${k.message}', style: TextStyle(fontSize: 10.5, color: scheme.primary), maxLines: 2, overflow: TextOverflow.ellipsis),
      ],
      if (e.ci.isNotEmpty) ...[
        PanelCaption('CI · LAST RUNS', top: 8),
        for (final r in e.ci.take(8))
          Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: Row(
              children: [
                Expanded(child: Text('${r.repo.contains('/') ? r.repo.split('/').last : r.repo} · ${r.name}${r.branch == null ? '' : ' · ${r.branch}'}${r.sha == null || r.sha!.isEmpty ? '' : ' · ${r.sha}'}', style: mono, overflow: TextOverflow.ellipsis)),
                Text(r.outcome.toUpperCase(), style: GoogleFonts.ibmPlexMono(fontSize: 9, fontWeight: FontWeight.w500, color: r.bad ? scheme.primary : colors.mutedInk)),
              ],
            ),
          ),
      ],
    ];
  }
}

/// An ask waiting for a decision: what it would do (its dry run), who asked, Approve or Reject.
/// A deploy or a scale opens its pull request on approval; a restart runs through the operator.
class _AskRow extends StatelessWidget {
  const _AskRow({required this.ask, required this.writer});
  final Ask ask;
  final bool writer;

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final EstateColors colors = context.estate;
    final String? error = state.askErrors[ask.id];
    return Card(
      key: ValueKey('ask:${ask.id}'),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            Text(ask.request, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
            Text('${ask.why}${ask.actorEmail == null ? '' : ' · asked by ${ask.actorEmail}'}', style: TextStyle(fontSize: 11.5, color: colors.mutedInk)),
            if (ask.dryRun != null && ask.dryRun!.summary.isNotEmpty) Text(ask.dryRun!.summary, style: GoogleFonts.ibmPlexMono(fontSize: 9.5, color: colors.mutedInk)),
            for (final line in (ask.dryRun?.lines ?? const <String>[]).take(6)) Text(line, style: GoogleFonts.ibmPlexMono(fontSize: 9.5, color: colors.mutedInk)),
            if (error != null) Text(error, style: TextStyle(fontSize: 11, color: scheme.primary)),
            Row(
              spacing: 8,
              children: [
                FilledButton(
                  onPressed: writer && !state.actionBusy ? () => state.approveAsk(ask.id) : null,
                  style: FilledButton.styleFrom(backgroundColor: scheme.onSurface, foregroundColor: scheme.surface, minimumSize: const Size(0, 30)),
                  child: Text(ask.kind == 'restart' ? 'Approve · run' : 'Approve · open PR'),
                ),
                OutlinedButton(
                  onPressed: writer ? () => state.rejectAsk(ask.id, 'not now') : null,
                  style: OutlinedButton.styleFrom(side: BorderSide(color: colors.border), minimumSize: const Size(0, 30)),
                  child: const Text('Reject'),
                ),
                if (!writer) Expanded(child: Text('Sign in through Cloudflare Access to decide.', style: TextStyle(fontSize: 10.5, color: scheme.primary))),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Copy a link to the clipboard (the secondary affordance beside the links that open in a new
/// tab); the toast says so.
Future<void> copyLink(ConsoleState state, String? url, String what) async {
  if (url == null || url.isEmpty) {
    state.showToast('No link for $what');
    return;
  }
  try {
    await Clipboard.setData(ClipboardData(text: url));
    state.showToast('Copied the link · $url');
  } catch (error) {
    state.showToast('Could not copy the link · $url');
  }
}

/// A live pull request: title, repo#number, author, the console badge, the stages PR → LAB →
/// PROD, the state, and the links to GitHub.
class PrCard extends StatelessWidget {
  const PrCard({super.key, required this.pr, this.compact = false});
  final DeliveryPr pr;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final TextTheme text = Theme.of(context).textTheme;
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final EstateColors colors = context.estate;
    final Color ember = EstateTokens.accents['ember']!;
    final TextStyle meta = GoogleFonts.ibmPlexMono(fontSize: 9.5, color: const Color(0xFF8A857C));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 5,
          children: [
            Row(
              children: [
                Text(pr.id, style: GoogleFonts.ibmPlexMono(fontSize: 10.5, fontWeight: FontWeight.w500, color: ember)),
                if (pr.byConsole) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                    decoration: BoxDecoration(border: Border.all(color: colors.border), borderRadius: BorderRadius.circular(EstateShape.control)),
                    child: Text('BY CONSOLE', style: GoogleFonts.ibmPlexMono(fontSize: 8, fontWeight: FontWeight.w500, color: colors.mutedInk)),
                  ),
                ],
                const Spacer(),
                Text(pr.isPromotion && pr.open ? 'PROMOTION · DEVELOPMENT → MAIN' : pr.statusWord, style: GoogleFonts.ibmPlexMono(fontSize: 9.5, fontWeight: FontWeight.w500, color: pr.statusAccent ? scheme.primary : scheme.onSurface)),
              ],
            ),
            Text(pr.title, style: text.bodyLarge!.copyWith(fontSize: 13)),
            Text(pr.meta, style: meta),
            if (pr.askId != null) Text('ask ${pr.askId}${pr.applied != null ? ' · applied to the cluster' : ''}', style: meta),
            if (pr.conflict && pr.askId != null)
              Row(
                key: ValueKey('conflict:${pr.id}'),
                children: [
                  Expanded(child: Text('Conflicts with main: another change merged first.', style: TextStyle(fontSize: 11.5, color: scheme.primary))),
                  TextButton(
                    onPressed: state.writerEmail == null || state.rerendering.contains(pr.askId) ? null : () => state.rerenderAsk(pr.askId!),
                    child: Text(state.rerendering.contains(pr.askId) ? 'Re-rendering…' : 'Re-render on main'),
                  ),
                ],
              ),
            for (final s in pr.stages) StageBar(stage: s),
            if (!compact)
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  OutlinedButton(onPressed: () => state.viewPrCode(pr), style: OutlinedButton.styleFrom(side: BorderSide(color: colors.border), minimumSize: const Size(0, 30)), child: const Text('View code')),
                  TextButton(onPressed: () => state.openUrl(pr.url, what: pr.id), child: const Text('Open PR ↗')),
                  if (pr.open && !pr.draft) TextButton(onPressed: () => state.openUrl(pr.url, what: pr.id), child: const Text('Review on GitHub ↗')),
                  if (pr.open) TextButton(onPressed: () => state.openUrl(pr.url, what: pr.id), child: const Text('Merge on GitHub ↗')),
                  IconButton(onPressed: () => copyLink(state, pr.url, pr.id), tooltip: 'Copy link', visualDensity: VisualDensity.compact, iconSize: 16, icon: const Icon(Icons.content_copy_outlined)),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class ChangeCard extends StatelessWidget {
  const ChangeCard({super.key, required this.change, this.compact = false});
  final Change change;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final TextTheme text = Theme.of(context).textTheme;
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final EstateColors colors = context.estate;
    final Color ember = EstateTokens.accents['ember']!;
    final TextStyle meta = GoogleFonts.ibmPlexMono(fontSize: 9.5, color: const Color(0xFF8A857C));
    final bool canApprove = !change.blocked && change.approvedN < change.approvers;
    final bool canMerge = !change.blocked && change.approvedN >= change.approvers && change.status == ChangeStatus.ready;
    final bool canPromote = change.hasProd && change.status == ChangeStatus.inDev;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 5,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(change.id, style: GoogleFonts.ibmPlexMono(fontSize: 10.5, fontWeight: FontWeight.w500, color: ember)),
                Text(change.statusWord, style: GoogleFonts.ibmPlexMono(fontSize: 9.5, fontWeight: FontWeight.w500, color: change.status.accent ? scheme.primary : scheme.onSurface)),
              ],
            ),
            Text(change.title, style: text.bodyLarge!.copyWith(fontSize: 13)),
            Text(change.meta, style: meta),
            for (final (check, ok, note) in change.checks)
              Text(ok ? '✓ $check' : '✗ $check · ${note ?? ''}', style: GoogleFonts.ibmPlexMono(fontSize: 9.5, color: ok ? colors.mutedInk : scheme.primary)),
            Text(change.why, style: text.bodySmall!.copyWith(color: change.blocked ? scheme.primary : colors.mutedInk)),
            for (final s in change.stages) StageBar(stage: s),
            if (!compact)
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  OutlinedButton(onPressed: () => state.viewCode(change), style: OutlinedButton.styleFrom(side: BorderSide(color: colors.border), minimumSize: const Size(0, 30)), child: const Text('View code')),
                  TextButton(onPressed: () => state.showToast('Opened PR #${change.pr} in GitHub (simulated)'), child: const Text('Open PR ↗')),
                  if (canApprove) OutlinedButton(onPressed: () => state.showToast('Approved PR #${change.pr} (demo reviewer)'), style: OutlinedButton.styleFrom(minimumSize: const Size(0, 30)), child: const Text('Approve (demo reviewer)')),
                  if (canMerge) FilledButton(onPressed: () => state.showToast('Merged PR #${change.pr} → deploying dev'), style: FilledButton.styleFrom(backgroundColor: scheme.onSurface, minimumSize: const Size(0, 30)), child: Text(change.hasProd ? 'Merge → deploy dev' : 'Merge → apply')),
                  if (canPromote) FilledButton(onPressed: () => state.showToast('Promoting PR #${change.pr} to prod · 10% canary'), style: FilledButton.styleFrom(backgroundColor: scheme.onSurface, minimumSize: const Size(0, 30)), child: const Text('Promote to prod')),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// A change stage bar: DEV / PROD / TENANT (the board) or PR / LAB / PROD (live), a fill and a
/// label.
class StageBar extends StatelessWidget {
  const StageBar({super.key, required this.stage});
  final Stage stage;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final EstateColors colors = context.estate;
    final bool done = stage.fill >= 1;
    return Row(
      children: [
        SizedBox(width: 50, child: Text(stage.name, style: GoogleFonts.ibmPlexMono(fontSize: 9, color: colors.mutedInk))),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(EstateShape.bar),
            child: LinearProgressIndicator(value: stage.fill, minHeight: 6, backgroundColor: colors.quiet, color: done ? scheme.onSurface : scheme.primary),
          ),
        ),
        SizedBox(width: 72, child: Text(stage.label, textAlign: TextAlign.right, style: GoogleFonts.ibmPlexMono(fontSize: 9.5, color: colors.mutedInk))),
      ],
    );
  }
}
