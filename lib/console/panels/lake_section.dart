import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/estate_theme.dart';
import '../model/estate_data.dart';
import 'ml_workspace_section.dart' show MlStatusChip;
import 'panel_widgets.dart';

/// The data lake on a datalake node's Now tab, above the generic readings: Garage's health, its
/// nodes with their data disks, the buckets with their newest prefixes and their grants, the
/// source pollers' CronJob health and the S3 endpoints, as the ops service reads them (Garage's
/// admin API and an S3 listing). Nothing here is a link: the lake has no UI to open. A failed read
/// is one muted line.
class LakeSection extends StatelessWidget {
  const LakeSection({super.key, required this.lake});
  final LakeWorkspace lake;

  /// The prefixes a bucket lists (the newest writes) before it counts the rest.
  static const int prefixesShown = 4;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final EstateColors colors = context.estate;
    final TextStyle mono = GoogleFonts.ibmPlexMono(fontSize: 10.5, color: scheme.onSurface);
    final TextStyle small = GoogleFonts.ibmPlexMono(fontSize: 10, color: scheme.onSurface);
    final TextStyle meta = GoogleFonts.ibmPlexMono(fontSize: 9.5, color: colors.mutedInk);
    final TextStyle muted = TextStyle(fontSize: 11.5, color: colors.mutedInk);
    final TextStyle runner = Theme.of(context).textTheme.labelSmall!;
    TextStyle word(Color color) => GoogleFonts.ibmPlexMono(fontSize: 8.5, fontWeight: FontWeight.w500, color: color);
    final LakeHealth? health = lake.health;
    final LakeEndpoints? endpoints = lake.endpoints;
    final String readLine = [if (lake.version case final String v) 'Garage $v', if (lake.readAt != null) 'read ${clockWords(lake.readAt)}'].join(' · ');
    Widget endpoint(String what, List<Widget> values, {Widget? chip}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 6,
            children: [
              SizedBox(width: 44, child: Text(what, style: meta, maxLines: 1, softWrap: false)),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: values)),
              ?chip,
            ],
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelCaption('DATA LAKE · GARAGE', top: 0),
        if (lake.failed)
          Text('Lake not read · ${lake.error}', style: muted, maxLines: 3, overflow: TextOverflow.ellipsis)
        else ...[
          if (readLine.isNotEmpty) Text(readLine, style: meta, maxLines: 1, overflow: TextOverflow.ellipsis),
          // HEALTH: the status word in the error colour unless healthy; every count in the tooltip.
          const PanelCaption('HEALTH'),
          if (health == null)
            Text('Health not read', style: muted)
          else
            _tip(
              health.countsWords,
              Row(
                children: [
                  Text(health.statusWord, style: mono.copyWith(color: health.healthy ? scheme.onSurface : health.status == null ? colors.mutedInk : scheme.error)),
                  if (health.detailWords.isNotEmpty) Flexible(child: Text(' · ${health.detailWords}', style: mono, maxLines: 2, overflow: TextOverflow.ellipsis)),
                ],
              ),
            ),
          // NODES: up or down, and the data disk's free share as the node strip draws its disks.
          const PanelCaption('NODES'),
          if (lake.nodes.isEmpty) Text('No nodes read', style: muted),
          for (final n in lake.nodes)
            _LakeRow(
              tooltip: n.tooltip,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 3,
                children: [
                  Row(
                    spacing: 6,
                    children: [
                      Expanded(child: Text(n.label, style: mono, maxLines: 1, overflow: TextOverflow.ellipsis)),
                      if (n.down && n.lastSeenWords != null) Text(n.lastSeenWords!, style: meta),
                      Text(n.upWord, style: word(n.down ? scheme.error : n.isUp == true ? scheme.onSurface : colors.mutedInk)),
                    ],
                  ),
                  Row(
                    spacing: 6,
                    children: [
                      if (n.dataFree case final double free)
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(EstateShape.bar),
                            // A node that is down reports nothing new: its last bar in the outline.
                            child: LinearProgressIndicator(value: free, minHeight: 6, backgroundColor: colors.quiet, color: n.down ? scheme.outline : n.dataLow ? scheme.error : scheme.onSurface, semanticsLabel: '${n.hostname} data ${n.dataWords}'),
                          ),
                        ),
                      Text(n.dataWords, style: n.dataTotal == null ? meta : meta.copyWith(color: scheme.onSurface)),
                    ],
                  ),
                ],
              ),
            ),
          // BUCKETS: size and last write, the newest prefixes indented under each, then its grants.
          PanelCaption(lake.bucketsCaption),
          if (lake.buckets.isEmpty) Text('No buckets yet', style: muted),
          for (final b in lake.buckets)
            _LakeRow(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 2,
                children: [
                  _tip(
                    b.tooltip,
                    Row(
                      spacing: 6,
                      children: [
                        Expanded(child: Text(b.name, style: mono, maxLines: 1, overflow: TextOverflow.ellipsis)),
                        Text('${b.sizeWords} · ${b.lastWrite == null ? 'no writes yet' : lake.ageWords(b.lastWrite)}', style: meta),
                      ],
                    ),
                  ),
                  for (final p in b.prefixesByWrite.take(prefixesShown))
                    _tip(
                      [
                        '${b.name}/${p.prefix}',
                        p.sizeWords,
                        if (p.truncated) 'counted to the listing cap',
                        if (p.lastModified != null) 'last write ${clockWords(p.lastModified)}',
                      ].join(' · '),
                      Padding(
                        padding: const EdgeInsets.only(left: 12),
                        child: Row(
                          spacing: 6,
                          children: [
                            Expanded(child: Text(p.prefix, style: small, maxLines: 1, overflow: TextOverflow.ellipsis)),
                            Text('${p.sizeWords} · ${lake.ageWords(p.lastModified)}', style: meta),
                          ],
                        ),
                      ),
                    ),
                  if (b.prefixes.length > prefixesShown) Padding(padding: const EdgeInsets.only(left: 12), child: Text('+${b.prefixes.length - prefixesShown} more', style: meta)),
                  if (b.grants.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: Text(b.grantsWords, style: runner, maxLines: 3, overflow: TextOverflow.ellipsis)),
                ],
              ),
            ),
          // POLLERS: the last Job's status as a chip, LATE and SUSPENDED beside it; the schedule in
          // words and the last success under the name.
          PanelCaption(lake.pollersCaption),
          if (lake.pollers.isEmpty) Text('No pollers yet', style: muted),
          for (final p in lake.pollers)
            _LakeRow(
              tooltip: [
                p.namespace == null ? p.name : '${p.namespace}/${p.name}',
                if (p.schedule != null) 'cron ${p.schedule}',
                if (p.lastJob case final LakeJob job) 'last job ${job.name.isEmpty ? '—' : job.name} ${job.status.isEmpty ? '—' : job.status}${job.durationS == null ? '' : ' in ${job.durationWords}'}',
                if (p.lastScheduleAt != null) 'last scheduled ${clockWords(p.lastScheduleAt)}',
                if (p.active > 0) '${p.active} active',
              ].join(' · '),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 3,
                children: [
                  Row(
                    spacing: 4,
                    children: [
                      Expanded(child: Text(p.label, style: mono, maxLines: 1, overflow: TextOverflow.ellipsis)),
                      if (p.lastJob case final LakeJob job) MlStatusChip(job.status.isEmpty ? '—' : job.status, kind: job.statusKind),
                      if (p.late) MlStatusChip('LATE', kind: 'late', tooltip: 'Late against its schedule${p.lastScheduleAt == null ? '' : ' · last scheduled ${lake.ageWords(p.lastScheduleAt)}'}'),
                      if (p.suspended) const MlStatusChip('SUSPENDED', kind: 'cancelled', tooltip: 'Suspended: no new Jobs are scheduled'),
                    ],
                  ),
                  Text(
                    [
                      p.scheduleWords,
                      p.lastSuccessAt == null ? 'no success yet' : 'last success ${lake.ageWords(p.lastSuccessAt)}',
                      if (p.lastJob == null) 'no runs yet',
                      if (p.active > 0) '${p.active} running',
                    ].join(' · '),
                    style: meta,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          // ENDPOINTS: words, not links; the LAN ones carry TRANSITIONAL while the host pipeline lives.
          if (endpoints != null && !endpoints.isEmpty) ...[
            const PanelCaption('ENDPOINTS'),
            if (endpoints.inCluster case final String url) endpoint('cluster', [Text(url, style: mono, maxLines: 1, overflow: TextOverflow.ellipsis)]),
            if (endpoints.lan.isNotEmpty)
              endpoint(
                'LAN',
                [for (final url in endpoints.lan) Text(url, style: mono, maxLines: 1, overflow: TextOverflow.ellipsis)],
                chip: endpoints.lanTransitional ? const MlStatusChip('TRANSITIONAL', kind: 'unknown', tooltip: 'For the host pipeline until it retires; workloads use the in-cluster endpoint') : null,
              ),
            if (endpoints.region case final String region) endpoint('region', [Text(region, style: mono)]),
          ],
        ],
      ],
    );
  }
}

/// [child] with a tooltip saying [message]; [child] alone when there is nothing to say.
Widget _tip(String? message, Widget child) => message == null || message.isEmpty ? child : Tooltip(message: message, waitDuration: const Duration(milliseconds: 400), child: child);

/// The section's list row: the panel's hairline under it and a tooltip saying what the row holds.
/// It takes no tap: the lake has no UI to open.
class _LakeRow extends StatelessWidget {
  const _LakeRow({required this.child, this.tooltip});
  final Widget child;
  final String? tooltip;

  @override
  Widget build(BuildContext context) => _tip(
        tooltip,
        Container(
          constraints: const BoxConstraints(minHeight: 28),
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: context.estate.quiet))),
          alignment: Alignment.centerLeft,
          child: child,
        ),
      );
}
