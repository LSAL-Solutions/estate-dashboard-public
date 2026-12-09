import 'dart:async';

import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/estate_theme.dart';
import '../console_state.dart';
import '../model/estate_data.dart';
import '../live/palette.dart';

/// One row of the table: the id it selects, its cells, and whether it draws in the accent
/// (a pod that is not ready).
typedef _Row = (String, List<String>, bool);

/// "Everything on the map, as a table": the List view of every map, and
/// the fleet table behind "Show all" (live: the workload's real pods; a row opens its logs; an
/// ml node's lists the Dagster runs, and a row opens the run in Dagster; a datalake node's lists
/// every prefix in the lake, and a row opens nothing: the lake has no UI).
class TableView extends StatelessWidget {
  const TableView({super.key});

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final EstateColors colors = context.estate;
    final (List<String> columns, List<_Row> rows, String head) = _rows(state);
    final bool pods = state.view == ConsoleView.estate && state.fleet != null && EstateData.isLive;
    // An ml node's runs table: the ML workspace's Dagster runs.
    final bool runs = pods && state.fleetRuns;
    // A datalake node's prefixes table: every bucket's prefixes, newest write first.
    final bool prefixes = pods && !runs && state.fleetPrefixes;
    // A cluster node's table: the pods on it, from every workload.
    final bool nodePods = pods && !runs && !prefixes && EstateData.k8sNode(state.fleet) != null;
    // The cells a bad row draws in the accent: READY and LAST REASON, or READY and RESTARTS; a
    // failed run's STATUS; no prefix is bad.
    final Set<int> accentCols = runs ? const {2} : prefixes ? const {} : nodePods ? const {2, 3} : const {2, 4};
    final (String, bool, bool)? switchTo = _switchTo(state);
    const bool sortable = true;
    List<_Row> sorted = rows;
    if (sortable && state.sortCol != null) {
      final int ci = columns.indexOf(state.sortCol!);
      if (ci >= 0) {
        sorted = [...rows]..sort((a, b) {
            final num? na = num.tryParse(a.$2[ci].replaceAll(RegExp(r'[^0-9.\-]'), ''));
            final num? nb = num.tryParse(b.$2[ci].replaceAll(RegExp(r'[^0-9.\-]'), ''));
            final int cmp = (na != null && nb != null) ? na.compareTo(nb) : a.$2[ci].compareTo(b.$2[ci]);
            return state.sortDesc ? -cmp : cmp;
          });
      }
    }
    final TextStyle header = GoogleFonts.ibmPlexMono(fontSize: 9, letterSpacing: 1.1, color: colors.mutedInk);
    return LayoutBuilder(builder: (context, box) {
      // A phone: eight columns would cut every name to four letters; each row is two lines instead.
      if (box.maxWidth < 560) return _Compact(head: head, columns: columns, rows: sorted, selected: _selectedId(state), accentCols: accentCols, onTap: prefixes ? null : (id) => _select(state, id), height: box.maxHeight);
      return _table(context, state, scheme, colors, columns, sorted, head, header, pods: pods, nodePods: nodePods, runs: runs, prefixes: prefixes, sortable: sortable, accentCols: accentCols, switchTo: switchTo);
    });
  }

  Widget _table(BuildContext context, ConsoleState state, ColorScheme scheme, EstateColors colors, List<String> columns, List<_Row> sorted, String head, TextStyle header,
      {required bool pods, required bool nodePods, required bool runs, required bool prefixes, required bool sortable, required Set<int> accentCols, required (String, bool, bool)? switchTo}) {
    return Semantics(
      label: 'Everything on the map, as a table',
      container: true,
      child: Container(
        height: 596,
        decoration: BoxDecoration(color: colors.paper, border: Border.all(color: scheme.onSurface, width: 2.4)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
              color: colors.ground,
              child: Row(
                children: [
                  Expanded(child: Text(head, style: GoogleFonts.ibmPlexMono(fontSize: 9.5, color: colors.mutedInk))),
                  // An ml node's two tables (its Dagster runs and its pods), a datalake node's (the lake's
                  // prefixes and its pods).
                  if (switchTo case (final String label, final bool toRuns, final bool toPrefixes)) ...[
                    OutlinedButton(onPressed: () => state.showFleet(state.fleet, runs: toRuns, prefixes: toPrefixes), style: OutlinedButton.styleFrom(minimumSize: const Size(0, 26), side: BorderSide(color: colors.border), textStyle: const TextStyle(fontSize: 11)), child: Text(label)),
                    const SizedBox(width: 6),
                  ],
                  if (state.fleet != null)
                    OutlinedButton(onPressed: () => state.showFleet(null), style: OutlinedButton.styleFrom(minimumSize: const Size(0, 26), side: BorderSide(color: colors.border), textStyle: const TextStyle(fontSize: 11)), child: const Text('← All services')),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(color: colors.ground, border: Border(bottom: BorderSide(color: scheme.onSurface))),
              child: Row(
                children: [
                  for (final (i, c) in columns.indexed)
                    Expanded(
                      flex: _flex(i, pods: pods, nodePods: nodePods, runs: runs, prefixes: prefixes),
                      child: sortable
                          ? InkWell(
                              onTap: () => state.sortBy(c),
                              child: Text('$c${state.sortCol == c ? (state.sortDesc ? ' ↓' : ' ↑') : ''}', style: header),
                            )
                          : Text(c, style: header),
                    ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                children: [
                  for (final (id, cells, accent) in sorted)
                    Builder(builder: (context) {
                      final bool selected = _selectedId(state) == id;
                      return InkWell(
                        // A prefix row opens nothing: the lake has no UI.
                        onTap: prefixes ? null : () => _select(state, id),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 34),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: selected ? scheme.primary.withValues(alpha: 0.05) : null,
                            border: Border(left: BorderSide(color: selected ? scheme.primary : Colors.transparent, width: 3), bottom: BorderSide(color: colors.quiet)),
                          ),
                          child: Row(
                            children: [
                              for (final (i, cell) in cells.indexed)
                                Expanded(
                                  flex: _flex(i, pods: pods, nodePods: nodePods, runs: runs, prefixes: prefixes),
                                  child: Text(cell, style: GoogleFonts.ibmPlexMono(fontSize: 11.5, color: cell == 'ALERT' || cell.startsWith('no golden') || (accent && accentCols.contains(i)) ? scheme.primary : scheme.onSurface), overflow: TextOverflow.ellipsis),
                                ),
                            ],
                          ),
                        ),
                      );
                    }),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Column widths; the pods tables give their names room, the runs table its jobs and starts, the
  /// prefixes table its prefixes and last writes.
  static int _flex(int i, {bool pods = false, bool nodePods = false, bool runs = false, bool prefixes = false}) {
    final List<int> flex = runs ? const [9, 16, 9, 6, 7, 15, 8] : prefixes ? const [10, 20, 8, 8, 14] : nodePods ? const [24, 16, 8, 8, 12] : pods ? const [22, 9, 7, 8, 12, 7, 7, 8] : const [14, 11, 10, 9, 8, 8, 8, 9];
    return flex[i.clamp(0, flex.length - 1)];
  }

  /// The other table of an ml or a datalake node's fleet, as (label, runs, prefixes) for
  /// [ConsoleState.showFleet]: `Pods` from its runs or its prefixes (when a workload runs behind
  /// it), `Dagster runs` or `Prefixes` from its pods (when Dagster or the lake was read); null for
  /// every other table.
  static (String, bool, bool)? _switchTo(ConsoleState state) {
    final String? id = state.fleet;
    if (id == null || !EstateData.isLive || state.view != ConsoleView.estate) return null;
    final ServiceNode? n = EstateData.nodeOrNull(id);
    if (n == null) return null;
    if (n.inMlNamespace) {
      if (state.fleetRuns) return n.workload == null ? null : ('Pods', false, false);
      final MlWorkspace? ml = EstateData.ml;
      return ml == null || ml.failed ? null : ('Dagster runs', true, false);
    }
    if (n.inLakeNamespace) {
      if (state.fleetPrefixes) return n.workload == null ? null : ('Pods', false, false);
      final LakeWorkspace? lake = EstateData.lake;
      return lake == null || lake.failed ? null : ('Prefixes', false, true);
    }
    return null;
  }

  String? _selectedId(ConsoleState state) => switch (state.view) {
        ConsoleView.estate || ConsoleView.work || ConsoleView.delivery || ConsoleView.data || ConsoleView.schedules => state.fleet != null && EstateData.isLive ? (state.fleetRuns || state.fleetPrefixes || EstateData.k8sNode(state.fleet) != null ? null : state.logs ? state.logsPodName : null) : state.sel,
        ConsoleView.platform => state.psel,
        ConsoleView.agents => state.asel,
        ConsoleView.models => state.msel,
      };

  void _select(ConsoleState state, String id) {
    switch (state.view) {
      case ConsoleView.estate || ConsoleView.work || ConsoleView.delivery || ConsoleView.data || ConsoleView.schedules:
        if (state.fleet == null) {
          state.select(id);
        } else if (EstateData.isLive && state.fleetRuns) {
          // A run row opens the run in Dagster, in a new tab.
          unawaited(state.openMlRun(id));
        } else if (EstateData.isLive && state.fleetPrefixes) {
          // A prefix row opens nothing: the lake has no UI.
        } else if (EstateData.isLive && EstateData.k8sNode(state.fleet) != null) {
          // A pod row of a cluster node opens its workload on the map.
          state.openWorkload(id);
        } else if (EstateData.isLive) {
          // A pod row opens the Logs editor on that pod.
          state.openPodLogs(id);
        }
      case ConsoleView.platform:
        state.selectPlatformService(id);
      case ConsoleView.agents:
        state.selectAgent(id);
      case ConsoleView.models:
        state.selectModel(id);
    }
  }

  /// The ML workspace's Dagster runs as the service lists them (newest first, at most 20): the
  /// run's first eight, the job, the status (a failure in the accent), the env, the pool, the
  /// start in the reader's time and its age, the duration. A row opens the run in Dagster.
  static (List<String>, List<_Row>, String) _runRows() {
    const List<String> columns = ['RUN', 'JOB', 'STATUS', 'ENV', 'POOL', 'STARTED', 'DURATION'];
    final MlWorkspace? ml = EstateData.ml;
    if (ml == null) return (columns, const [], 'DAGSTER RUNS · NOT READ · THE SERVICE SENT NO ML BLOCK');
    if (ml.failed) return (columns, const [], 'DAGSTER NOT READ · ${ml.error}');
    final int failed = ml.runs.where((r) => r.statusKind == 'failed').length;
    return (
      columns,
      [
        for (final r in ml.runs)
          (r.id, [r.id8, r.job, r.status.isEmpty ? '—' : r.status, r.env ?? '—', r.pool ?? '—', r.startedAt == null ? '—' : '${clockWords(r.startedAt)} · ${ml.ageWords(r.startedAt)}', r.durationWords], r.statusKind == 'failed'),
      ],
      ml.runs.isEmpty ? 'DAGSTER RUNS · NONE READ YET' : 'DAGSTER RUNS · ${ml.runs.length} · $failed failed · newest first · a row opens it in Dagster',
    );
  }

  /// Every prefix in the lake, the newest write first: the bucket, the prefix, its objects (`240+`
  /// when the listing stopped at its cap), its size, the last write in the reader's time with its
  /// age. A row opens nothing.
  static (List<String>, List<_Row>, String) _prefixRows() {
    const List<String> columns = ['BUCKET', 'PREFIX', 'OBJECTS', 'SIZE', 'LAST WRITE'];
    final LakeWorkspace? lake = EstateData.lake;
    if (lake == null) return (columns, const [], 'LAKE PREFIXES · NOT READ · THE SERVICE SENT NO LAKE BLOCK');
    if (lake.failed) return (columns, const [], 'LAKE NOT READ · ${lake.error}');
    final List<(LakeBucket, LakePrefix)> all = lake.prefixesByWrite;
    final int buckets = {for (final (b, _) in all) b.name}.length;
    return (
      columns,
      [
        for (final (b, p) in all)
          ('${b.name}/${p.prefix}', [b.name, p.prefix, p.objectsCount, bytesWords(p.bytes), p.lastModified == null ? '—' : '${clockWords(p.lastModified)} · ${lake.ageWords(p.lastModified)}'], false),
      ],
      all.isEmpty
          ? 'LAKE PREFIXES · NONE YET · ${lake.buckets.length} BUCKET${lake.buckets.length == 1 ? '' : 'S'}'
          : 'LAKE PREFIXES · ${all.length} IN $buckets BUCKET${buckets == 1 ? '' : 'S'} · newest write first${all.any((e) => e.$2.truncated) ? ' · + = counted to the listing cap' : ''}',
    );
  }

  (List<String>, List<_Row>, String) _rows(ConsoleState state) {
    String k(double v) => v >= 1000 ? '${(v / 1000).toStringAsFixed(1)}k' : v.round().toString();
    switch (state.view) {
      case ConsoleView.estate || ConsoleView.work || ConsoleView.delivery || ConsoleView.data || ConsoleView.schedules:
        if (state.fleet != null) {
          if (state.fleetRuns && EstateData.isLive) return _runRows();
          if (state.fleetPrefixes && EstateData.isLive) return _prefixRows();
          final K8sNode? node = EstateData.isLive ? EstateData.k8sNode(state.fleet) : null;
          if (node != null) {
            // Every workload's pods on this cluster node; a row opens the workload.
            final List<_Row> rows = [
              for (final n in EstateData.nodes)
                for (final p in n.pods ?? const <MapPod>[])
                  if (p.node == node.name) (n.id, [p.name, n.name, p.ready ? 'ready' : 'not ready', '${p.restarts}', n.namespace ?? n.group], !p.ready),
            ];
            final int notReady = rows.where((r) => r.$3).length;
            return (
              const ['POD', 'WORKLOAD', 'READY', 'RESTARTS', 'NAMESPACE'],
              rows,
              rows.isEmpty ? 'NO PODS ON ${node.name.toUpperCase()} · NOTHING TO LIST' : 'PODS ON ${node.name.toUpperCase()} · ${rows.length} · $notReady not ready · a row opens its workload',
            );
          }
          final ServiceNode n = EstateData.node(state.fleet!);
          if (EstateData.isLive) {
            // The workload's pods as `/k8s/workload` serves them: worst first.
            const List<String> columns = ['POD', 'NODE', 'READY', 'RESTARTS', 'LAST REASON', 'AGE', 'CPU', 'MEM'];
            final WorkloadDetail? d = state.fleet == state.sel ? state.detail : null;
            if (d == null) {
              return (columns, const [], n.workload == null ? 'NO WORKLOAD BEHIND ${n.name.toUpperCase()} · NOTHING TO LIST' : state.detailError != null ? 'PODS NOT READ · ${state.detailError}' : 'PODS · READING…');
            }
            return (
              columns,
              [for (final p in d.pods) (p.name, [p.name, p.node ?? '—', p.readyWords, '${p.restarts}', p.lastReason ?? (p.deleting ? 'deleting' : '—'), p.age, p.cpu, p.mem], p.bad)],
              'PODS · ${d.pods.length} · ${d.notReady} not ready · worst first · a row opens its logs',
            );
          }
          return (
            ['SERVICE', 'REGION', 'OWNER', 'THROUGHPUT', 'P99', 'ERRORS', 'SAT.', 'STATUS'],
            [
              for (int i = 1; i <= n.fleet.size; i++)
                ('${n.name}-${i.toString().padLeft(2, '0')}', ['${n.name}-${i.toString().padLeft(2, '0')}', i % 4 == 0 ? 'westeurope' : 'eastus2', n.owner, k(n.reading.thr / n.fleet.size), '${n.reading.p99 + (i <= n.fleet.bad ? 40 : -20 * (i % 3))} ms', '${(i <= n.fleet.bad ? n.reading.err : 0.2).toStringAsFixed(1)}%', '${(n.reading.sat * 100 - (i <= n.fleet.bad ? 0 : 30)).round()}%', i <= n.fleet.bad ? 'ALERT' : 'OK'], false),
            ],
            'FLEET · ${n.fleet.size} ${n.fleet.what} · ${n.fleet.bad} alerting · worst first',
          );
        }
        return (
          ['SERVICE', 'TYPE', 'OWNER', 'THROUGHPUT', 'P99', 'ERRORS', 'SAT.', 'STATUS'],
          [
            for (final n in EstateData.nodes)
              (n.id, [n.name, n.type, n.owner, n.reading.thrKnown ? k(n.reading.thr) : '—', n.reading.p99Known ? '${n.reading.p99} ms' : '—', n.reading.errKnown ? '${n.reading.err.toStringAsFixed(1)}%' : '—', n.reading.satKnown ? '${(n.reading.sat * 100).round()}%' : '—', n.alerting ? 'ALERT' : 'OK'], false),
          ],
          EstateData.isLive ? '${EstateData.nodes.length} SERVICES · ONE ROW EACH · — = NOT MEASURED' : '80 RESOURCES IN 12 FLEETS · ONE ROW PER FLEET · OPEN A SERVICE FOR ITS MEMBERS',
        );
      case ConsoleView.platform:
        // Live, the last two columns are the workload's revisions and memory limit, not the board's deploys and cost.
        final bool live = EstateData.isLive;
        return (
          ['SERVICE', 'TEAM', 'GOLDEN PATH', 'BEHIND', 'BY HAND', 'LEAD', live ? 'REVISIONS' : 'DEPLOYS/WK', live ? 'MEMORY GB' : 'COST/DAY'],
          [
            for (final s in EstateData.platformServices)
              (s.id, [s.id, s.team, s.template ?? 'no golden path', s.behind == 0 ? '—' : '${s.behind} v', s.drift.isEmpty ? '—' : '${s.drift.length}', s.lead == 0 ? '—' : '${s.lead} h', live ? '${s.revisions ?? 0}' : '${s.deploysPerWeek}', live ? ((s.memoryGb ?? 0) == 0 ? '—' : (s.memoryGb ?? 0).toStringAsFixed(1)) : '\$${s.costPerDay}'], false),
          ],
          '${EstateData.platformServices.length} ROWS',
        );
      case ConsoleView.agents:
        return (
          ['AGENT', 'KIND', 'OWNER', 'RUNS/H', 'STEPS', 'FAILED', 'TOKENS', 'STATUS'],
          [for (final a in EstateData.agents) (a.id, [a.id, a.kind, a.owner, '${a.rph}', '${a.steps}', '${a.fail}%', '${a.tok}M', state.stopped.contains(a.id) ? 'STOPPED' : a.status], false)],
          '${EstateData.agents.length} ROWS',
        );
      case ConsoleView.models:
        return (
          ['MODEL', 'RUNTIME', 'VERSION', 'REQ/S', 'TTFT', '429/ERR', 'QUOTA/GPU', 'COST/H'],
          [for (final m in EstateData.models) (m.id, [m.id, m.rt, m.ver, '${m.rps}', '${m.ttft} ms', '${m.err.toStringAsFixed(1)}%', '${(m.sat * 100).round()}%', '\$${m.cost.toStringAsFixed(0)}'], false)],
          '${EstateData.models.length} ROWS',
        );
    }
  }
}

/// The table on a phone: one row per thing, in two lines. The first column (its name) in full with
/// the last (its status, in the accent when bad) at the end; under it the other columns, a
/// descriptor as it is and a reading with its column's name, the readings not measured left out.
class _Compact extends StatelessWidget {
  const _Compact({required this.head, required this.columns, required this.rows, required this.selected, required this.accentCols, required this.onTap, required this.height});
  final String head;
  final List<String> columns;
  final List<_Row> rows;
  final String? selected;
  final Set<int> accentCols;
  final void Function(String id)? onTap;
  final double height;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final EstateColors colors = context.estate;
    final int last = columns.length - 1;
    // each reading stays whole ("sat 12%" never splits) and the dot stays with the reading before it
    String second(List<String> cells) => [
          for (int i = 1; i < last && i < cells.length; i++)
            if (cells[i] != '—' && cells[i].trim().isNotEmpty) (i <= 2 ? cells[i].toLowerCase() : '${columns[i].toLowerCase().replaceAll('.', '')} ${cells[i]}').replaceAll(' ', '\u00A0'),
        ].join('\u00A0· ');
    return Semantics(
      label: 'Everything on the map, as a list',
      container: true,
      child: Container(
        height: height.isFinite ? height : 596,
        decoration: BoxDecoration(color: colors.paper, borderRadius: BorderRadius.circular(EstateShape.card), border: Border.all(color: colors.border)),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              color: colors.ground,
              child: Text(head, style: GoogleFonts.ibmPlexMono(fontSize: 10.5, letterSpacing: 0.6, color: colors.mutedInk)),
            ),
            Expanded(
              child: ListView.separated(
                padding: EdgeInsets.zero,
                itemCount: rows.length,
                separatorBuilder: (_, _) => Divider(height: 1, color: colors.quiet),
                itemBuilder: (context, i) {
                  final (String id, List<String> cells, bool accent) = rows[i];
                  final String status = cells.length > last ? cells[last] : '';
                  final bool bad = status == 'ALERT' || (accent && accentCols.contains(last));
                  final bool on = selected == id;
                  final String under = second(cells);
                  return Material(
                    color: on ? scheme.primary.withValues(alpha: 0.05) : Colors.transparent,
                    child: InkWell(
                      onTap: onTap == null ? null : () => onTap!(id),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 56),
                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                        decoration: BoxDecoration(border: Border(left: BorderSide(color: on ? scheme.primary : Colors.transparent, width: 3))),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          spacing: 3,
                          children: [
                            Row(
                              spacing: 10,
                              children: [
                                Expanded(child: Text(cells.first, maxLines: 1, overflow: TextOverflow.ellipsis, style: GoogleFonts.archivo(fontSize: 15, fontWeight: FontWeight.w600, color: scheme.onSurface))),
                                // the console keeps red for failure (its primary is ink)
                                Text(status, style: GoogleFonts.ibmPlexMono(fontSize: 11.5, fontWeight: FontWeight.w500, color: bad ? LivePalette.ember : colors.mutedInk)),
                              ],
                            ),
                            if (under.isNotEmpty) Text(under, maxLines: 2, overflow: TextOverflow.ellipsis, style: GoogleFonts.ibmPlexMono(fontSize: 11.5, height: 1.4, color: colors.mutedInk)),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
