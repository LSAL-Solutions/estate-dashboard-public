import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/estate_theme.dart';
import '../console_state.dart';
import '../model/estate_data.dart';
import 'panel_widgets.dart';

/// The ML workspace on an ml node's Now tab, above the generic readings: the Dagster code
/// locations, the pools, the last runs, the assets and the schedules, as the ops service reads
/// them through Dagster's GraphQL API on the webserver. Every row with a page opens it in the
/// Dagster UI in a new tab (through [ConsoleState.openUrl]). A failed read is one muted line and
/// the Open link.
class MlWorkspaceSection extends StatelessWidget {
  const MlWorkspaceSection({super.key, required this.state, required this.ml});
  final ConsoleState state;
  final MlWorkspace ml;

  /// The runs the section lists; the fleet table ("Show all") lists every one the service sent.
  static const int runsShown = 6;

  /// The materialized assets the section lists before it counts the rest.
  static const int assetsShown = 8;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final EstateColors colors = context.estate;
    final TextStyle mono = GoogleFonts.ibmPlexMono(fontSize: 10.5, color: scheme.onSurface);
    final TextStyle meta = GoogleFonts.ibmPlexMono(fontSize: 9.5, color: colors.mutedInk);
    final TextStyle muted = TextStyle(fontSize: 11.5, color: colors.mutedInk);
    TextStyle word(Color color) => GoogleFonts.ibmPlexMono(fontSize: 8.5, fontWeight: FontWeight.w500, color: color);
    final String? host = ml.uiUrl == null ? null : Uri.tryParse(ml.uiUrl!)?.host;
    final List<MlAsset> materialized = ml.materialized;
    final int never = ml.neverMaterialized.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelCaption('ML WORKSPACE · DAGSTER', top: 0),
        Row(
          spacing: 6,
          children: [
            Expanded(
              child: ml.failed
                  ? Text('Dagster not read · ${ml.error}', style: muted, maxLines: 3, overflow: TextOverflow.ellipsis)
                  : Text([if (host != null && host.isNotEmpty) host, if (ml.readAt != null) 'read ${clockWords(ml.readAt)}'].join(' · '), style: meta, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
            if (ml.uiUrl != null)
              TextButton(
                onPressed: () => state.openUrl(ml.uiUrl, what: 'the Dagster UI'),
                style: TextButton.styleFrom(minimumSize: const Size(0, 28), padding: const EdgeInsets.symmetric(horizontal: 6), tapTargetSize: MaterialTapTargetSize.shrinkWrap, textStyle: const TextStyle(fontSize: 11.5)),
                child: const Text('Open in Dagster ↗'),
              ),
          ],
        ),
        if (!ml.failed) ...[
          // LOCATIONS: LOADED in the ink, NOT DEPLOYED muted, the error colour only for a deployed ERROR.
          const PanelCaption('LOCATIONS'),
          if (ml.locations.isEmpty) Text('No code locations read', style: muted),
          for (final l in ml.locations)
            _MlRow(
              onTap: l.url == null ? null : () => state.openUrl(l.url, what: l.name),
              tooltip: [?l.error, if (l.url != null) 'open in Dagster ↗'].join(' · '),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 2,
                children: [
                  Row(
                    spacing: 6,
                    children: [
                      Expanded(child: Text(l.label, style: mono, maxLines: 1, overflow: TextOverflow.ellipsis)),
                      Text(l.statusWord, style: word(l.failing ? scheme.error : l.deployed && l.status == 'LOADED' ? scheme.onSurface : colors.mutedInk)),
                    ],
                  ),
                  if (l.failing && l.error != null) Text(l.error!, style: TextStyle(fontSize: 10.5, color: scheme.error), maxLines: 2, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
          // POOLS: running of the limit per pool with what waits, then the run queue's ceiling.
          if (ml.poolsWords != null || ml.ceilingWords != null) ...[
            const PanelCaption('POOLS'),
            if (ml.poolsWords case final String pools) Text(pools, style: mono),
            if (ml.ceilingWords case final String ceiling) Text(ceiling, style: muted),
          ],
          // RUNS: the last six, newest first; the fleet table lists them all.
          PanelCaption(ml.runsCaption),
          if (ml.runs.isEmpty) Text('No runs yet', style: muted),
          for (final r in ml.runs.take(runsShown))
            _MlRow(
              onTap: () => state.openUrl(r.url, what: 'run ${r.id8}'),
              tooltip: ['Run ${r.id8}', if (r.origin.isNotEmpty) r.origin, 'open in Dagster ↗'].join(' · '),
              child: Row(
                spacing: 6,
                children: [
                  MlStatusChip(r.status.isEmpty ? '—' : r.status, kind: r.statusKind),
                  Expanded(child: Text(r.job, style: mono, maxLines: 1, overflow: TextOverflow.ellipsis)),
                  Text([?r.env, if (r.durationS != null) r.durationWords, if (r.startedAt != null) ml.ageWords(r.startedAt)].join(' · '), style: meta),
                ],
              ),
            ),
          // ASSETS: the materialized ones (late or failing first), then a count of the rest.
          PanelCaption('ASSETS · ${materialized.length} OF ${ml.assets.length} MATERIALIZED'),
          if (ml.assets.isEmpty) Text('No assets read', style: muted),
          for (final a in materialized.take(assetsShown))
            _MlRow(
              onTap: () => state.openUrl(a.url, what: a.key),
              tooltip: [a.key, if (a.group != null) 'group ${a.group}', if (a.partition != null) 'partition ${a.partition}', if (a.lastRunId != null) 'run ${a.lastRunId!.length > 8 ? a.lastRunId!.substring(0, 8) : a.lastRunId}', 'open in Dagster ↗'].join(' · '),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 3,
                children: [
                  Row(
                    spacing: 6,
                    children: [
                      Expanded(child: Text(a.key, style: mono, maxLines: 1, overflow: TextOverflow.ellipsis)),
                      Text(ml.ageWords(a.lastMaterializedAt), style: meta),
                    ],
                  ),
                  if (a.late || a.checks.isNotEmpty)
                    Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        if (a.late) MlStatusChip(a.lateWords, kind: 'late', tooltip: '${(a.minutesLate ?? 0).round()} min past its freshness policy'),
                        for (final c in a.checks) MlStatusChip(c.words, kind: c.statusKind, tooltip: 'check ${c.name} · ${c.status.isEmpty ? 'not run' : c.status}'),
                      ],
                    ),
                ],
              ),
            ),
          if (materialized.length > assetsShown) Text('+${materialized.length - assetsShown} more materialized', style: muted),
          if (never > 0) Padding(padding: const EdgeInsets.only(top: 4), child: Text('${materialized.isEmpty ? '' : '+'}$never never materialized', style: muted)),
          // SCHEDULES: RUNNING or STOPPED, the next tick in the reader's time; the crons in the tooltip.
          PanelCaption(ml.sensors.isEmpty ? 'SCHEDULES' : 'SCHEDULES · SENSORS'),
          if (ml.schedules.isEmpty && ml.sensors.isEmpty) Text('No schedules', style: muted),
          for (final s in ml.schedules)
            _MlRow(
              tooltip: [s.name, if (s.cron.isNotEmpty) s.cronWords].join(' · '),
              child: Row(
                spacing: 6,
                children: [
                  Expanded(child: Text(s.name, style: mono, maxLines: 1, overflow: TextOverflow.ellipsis)),
                  Text(s.status.isEmpty ? '—' : s.status, style: word(s.running ? scheme.onSurface : colors.mutedInk)),
                  if (s.running && s.nextTickAt != null) Text('next ${clockWords(s.nextTickAt)}', style: meta),
                ],
              ),
            ),
          for (final s in ml.sensors)
            _MlRow(
              child: Row(
                spacing: 6,
                children: [
                  Expanded(child: Text('${s.name} · sensor', style: mono, maxLines: 1, overflow: TextOverflow.ellipsis)),
                  Text(s.status.isEmpty ? '—' : s.status, style: word(s.running ? scheme.onSurface : colors.mutedInk)),
                ],
              ),
            ),
        ],
      ],
    );
  }
}

/// The panel's list row (the Access tab's): a hairline under it, a tap that opens the row's page
/// when it has one, and a tooltip saying what the row holds.
class _MlRow extends StatelessWidget {
  const _MlRow({required this.child, this.onTap, this.tooltip});
  final Widget child;
  final VoidCallback? onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final Widget row = Semantics(
      link: onTap != null,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 28),
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: context.estate.quiet))),
          alignment: Alignment.centerLeft,
          child: child,
        ),
      ),
    );
    final String? tip = tooltip;
    return tip == null || tip.isEmpty ? row : Tooltip(message: tip, waitDuration: const Duration(milliseconds: 400), child: row);
  }
}

/// A run's or a check's status as an M3 chip: the word in the house mono, coloured by its kind
/// from the theme's roles. `ok` (SUCCESS, SUCCEEDED) in the ink; `running` and `late` in the
/// tertiary role; `failed` in the error role on a faint error fill; `queued` and `unknown` on the
/// outline with muted ink; `cancelled` on the outline variant. It says, it does not act: the row
/// around it takes the tap and the focus, and its word joins the row's label for a screen reader
/// (a bare chip would be announced as an unchecked checkbox).
class MlStatusChip extends StatefulWidget {
  const MlStatusChip(this.label, {super.key, required this.kind, this.tooltip});
  final String label;
  final String kind;
  final String? tooltip;

  /// The label's and the border's colours for a kind.
  static (Color, Color) colorsFor(ColorScheme scheme, String kind) => switch (kind) {
        'ok' => (scheme.onSurface, scheme.onSurface),
        'running' || 'late' => (scheme.tertiary, scheme.tertiary),
        'failed' => (scheme.error, scheme.error),
        'cancelled' => (scheme.onSurfaceVariant, scheme.outlineVariant),
        _ => (scheme.onSurfaceVariant, scheme.outline),
      };

  @override
  State<MlStatusChip> createState() => _MlStatusChipState();
}

/// A chip sizes itself from its label's dry layout, and Flutter's RenderParagraph keeps that
/// measurement across a font change: a chip first laid out while the bundled IBM Plex Mono was
/// still loading (every first load on the web) keeps the fallback face's width and cuts its word
/// ("FAILU…"). Each font change rebuilds the chip under a new key, so it measures again in the
/// loaded face.
class _MlStatusChipState extends State<MlStatusChip> {
  int _fontChanges = 0;

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    super.dispose();
  }

  void _fontsChanged() {
    if (mounted) setState(() => _fontChanges += 1);
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final (Color ink, Color border) = MlStatusChip.colorsFor(scheme, widget.kind);
    final Widget chip = ExcludeFocus(
      child: Chip(
        key: ValueKey(_fontChanges),
        label: Text(widget.label, style: GoogleFonts.ibmPlexMono(fontSize: 8.5, fontWeight: FontWeight.w500, letterSpacing: 0.4, color: ink), maxLines: 1, overflow: TextOverflow.ellipsis),
        side: BorderSide(color: border),
        backgroundColor: widget.kind == 'failed' ? scheme.error.withValues(alpha: 0.08) : scheme.surfaceContainerLowest,
        padding: EdgeInsets.zero,
        labelPadding: const EdgeInsets.symmetric(horizontal: 6),
        visualDensity: const VisualDensity(horizontal: -4, vertical: -4),
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
    final String? tip = widget.tooltip;
    final Widget said = Semantics(label: widget.label, excludeSemantics: true, child: chip);
    return tip == null ? said : Tooltip(message: tip, child: said);
  }
}
