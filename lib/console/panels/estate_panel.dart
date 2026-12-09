import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/estate_theme.dart';
import '../console_state.dart';
import '../model/estate_config.dart';
import '../model/estate_data.dart';
import '../model/live_estate.dart';
import 'lake_section.dart';
import 'ml_workspace_section.dart';
import 'panel_widgets.dart';

/// The Estate right rail: "Selection" — the service detail with its tabs
/// (Now, SLO, Reach, Access, Runbook), the alert box and the actions.
class EstatePanel extends StatelessWidget {
  const EstatePanel({super.key});

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    // A cluster node from the strip: its own card, no service tabs.
    if (state.selectedK8sNode case final K8sNode node) return _NodePanel(state: state, node: node);
    final ServiceNode n = state.selected;
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final EstateColors colors = context.estate;
    final TextTheme text = Theme.of(context).textTheme;
    final bool live = EstateData.isLive;
    final WorkloadDetail? detail = live ? state.detail : null;
    // Live, the fleet line counts the workload's real pods once they are read; a node without a
    // workload (the edge, etcd) keeps the service's fleet words.
    bool fleetBad = n.fleet.bad > 0;
    String fleetLine = n.fleet.size >= 2 ? 'One of ${n.fleet.size} ${n.fleet.what} · ${fleetBad ? '${n.fleet.bad} alerting' : 'all healthy'}' : 'A single ${singular(n.type)}';
    if (live) {
      if (n.workload == null) {
        fleetLine = n.fleet.size >= 2 ? '${n.fleet.size} ${n.fleet.what}' : 'A single ${singular(n.type)}';
        fleetBad = false;
      } else if (detail != null) {
        fleetLine = detail.fleetLine;
        fleetBad = detail.notReady > 0;
      } else if (state.detailError != null) {
        fleetLine = 'Pods not read · ${state.detailError}';
        fleetBad = true;
      } else {
        fleetLine = 'Reading pods…';
        fleetBad = false;
      }
    }
    // An ml node's "Show all" lists the ML workspace's Dagster runs (its Runbook's READ step still
    // opens the pods); a failed Dagster read falls back to the pods.
    final MlWorkspace? ml = live ? EstateData.ml : null;
    final bool mlRuns = ml != null && !ml.failed && n.inMlNamespace;
    // A datalake node's "Show all" lists every prefix in the lake (its pods one switch away); a
    // failed lake read falls back to the pods.
    final LakeWorkspace? lake = live ? EstateData.lake : null;
    final bool lakePrefixes = lake != null && !lake.failed && n.inLakeNamespace;
    final bool showAll = mlRuns || lakePrefixes || (live ? detail != null && detail.pods.isNotEmpty : n.fleet.size >= 2);
    return PanelFrame(
      label: 'Selection',
      footer: _Actions(state: state, node: n),
      children: [
        PanelHead(
          kicker: '${n.type} · ${n.vendor}',
          name: n.name,
          lines: [
            Text(n.path, style: GoogleFonts.ibmPlexMono(fontSize: 10, color: colors.mutedInk)),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 4,
              children: [
                Text('Owner ${n.owner} · ${n.env} · ${n.costLine} · ', style: TextStyle(fontSize: 11.5, color: colors.mutedInk)),
                Text(fleetLine, style: TextStyle(fontSize: 11.5, color: fleetBad ? scheme.primary : colors.mutedInk)),
                // "Show all" opens the fleet table: the workload's pods live, the board's rows on the fixtures.
                if (showAll)
                  Tooltip(
                    message: mlRuns ? 'Every Dagster run read, newest first' : lakePrefixes ? 'Every prefix in the lake, newest write first' : '',
                    child: OutlinedButton(
                      onPressed: () => state.showFleet(n.id, runs: mlRuns, prefixes: lakePrefixes),
                      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 22), padding: const EdgeInsets.symmetric(horizontal: 6), side: BorderSide(color: colors.border), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(EstateShape.tag)), textStyle: const TextStyle(fontSize: 10.5)),
                      child: const Text('Show all'),
                    ),
                  ),
              ],
            ),
            // A CronJob's headline (`last run …`) is its one reading: the card says it above its detail.
            if (n.kind?.toLowerCase() == 'cronjob')
              if (n.reading.headline case (final String label, final String value)) Text('$label $value', style: GoogleFonts.ibmPlexMono(fontSize: 10, color: colors.mutedInk)),
            if (n.detail.isNotEmpty) Text(n.detail, style: TextStyle(fontSize: 11, color: n.statusBad ? scheme.primary : colors.mutedInk)),
            if (live) ...[
              _ReadAt(state: state),
              if (state.writerEmail != null) Text('acting as ${state.writerEmail}', style: GoogleFonts.ibmPlexMono(fontSize: 10, color: colors.mutedInk)),
            ] else
              Text('Open in Datadog ↗ · Grafana ↗ · Azure portal ↗', style: TextStyle(fontSize: 11, color: colors.mutedInk)),
          ],
        ),
        _Tabs(state: state),
        const SizedBox(height: 8),
        switch (state.etab) {
          EstateTab.now => _NowTab(state: state, node: n),
          EstateTab.slo => _SloTab(state: state, node: n),
          EstateTab.reach => _ReachTab(state: state, node: n),
          EstateTab.access => (EstateData.isLive && n.id == 'edge') ? const _LabAccess() : _AccessTab(state: state, node: n),
          EstateTab.runbook => _RunbookTab(state: state, node: n),
        },
        if (n.alerting && !state.silenced.contains(n.id)) _AlertBox(state: state, node: n),
        if (!EstateData.isLive) ...[
          if (state.audit.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final line in state.audit) Text(line, style: GoogleFonts.ibmPlexMono(fontSize: 9.5, color: colors.mutedInk)),
          ],
          const SizedBox(height: 8),
          Text('Reads run now. Actions show a dry run first. Everything is audited.', style: text.bodySmall!.copyWith(color: colors.mutedInk)),
        ],
      ],
    );
  }
}

/// "Read at 2026-10-02 09:15:00 · every 10 s", STALE with the reason when the poll fails.
class _ReadAt extends StatelessWidget {
  const _ReadAt({required this.state});
  final ConsoleState state;

  @override
  Widget build(BuildContext context) {
    final String at = EstateData.current.at;
    return Text(
      'Read at ${at.replaceFirst('T', ' ').substring(0, at.length.clamp(0, 19))} · every 10 s${state.staleReason == null ? '' : ' · STALE · ${state.staleReason}'}',
      style: TextStyle(fontSize: 11, color: state.staleReason == null ? context.estate.mutedInk : Theme.of(context).colorScheme.primary),
    );
  }
}

/// The identity card of a cluster node (`node:<name>`): every field the service sent (role,
/// arm, address and version, readiness, pods, memory, disk, CPU, local path, conditions,
/// taints, network policy state), its alerts, and the way to its pods table. Nothing acts on a
/// node yet.
class _NodePanel extends StatelessWidget {
  const _NodePanel({required this.state, required this.node});
  final ConsoleState state;
  final K8sNode node;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final EstateColors colors = context.estate;
    final TextTheme text = Theme.of(context).textTheme;
    final List<MapPod> pods = [for (final n in EstateData.nodes) for (final p in n.pods ?? const <MapPod>[]) if (p.node == node.name) p];
    final List<String> flags = node.pressureFlags;
    final double? cpu = node.cpuAllocatable;
    final String status = '${node.readyWords} · ${node.pods != null ? '${node.pods} pods running' : 'pods not read'}${node.roles.isNotEmpty ? ' · ${node.roles.join(', ')}' : ''}';
    return PanelFrame(
      label: 'Selection',
      footer: ActionFooter(
        children: [
          Text('ACTIONS · CHANGES THE ESTATE', style: text.labelSmall!.copyWith(color: scheme.onSurface)),
          Text('No actions on a node: cordon and drain are not wired to the operator.', style: TextStyle(fontSize: 10.5, color: colors.mutedInk)),
        ],
      ),
      children: [
        PanelHead(
          kicker: 'NODE · ${node.roleBadge}${node.arm != null ? ' · ARM ${node.arm!.toUpperCase()}' : ''}',
          name: node.name,
          lines: [
            if (node.ip != null || node.version != null) Text([?node.ip, ?node.version].join(' · '), style: GoogleFonts.ibmPlexMono(fontSize: 10, color: colors.mutedInk)),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 4,
              children: [
                Text(status, style: TextStyle(fontSize: 11.5, color: node.ready == false ? scheme.primary : colors.mutedInk)),
                if (pods.isNotEmpty)
                  OutlinedButton(
                    onPressed: () => state.showFleet(node.id),
                    style: OutlinedButton.styleFrom(minimumSize: const Size(0, 22), padding: const EdgeInsets.symmetric(horizontal: 6), side: BorderSide(color: colors.border), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(EstateShape.tag)), textStyle: const TextStyle(fontSize: 10.5)),
                    child: Text('Show pods · ${pods.length}'),
                  ),
              ],
            ),
            if (EstateData.isLive) _ReadAt(state: state),
          ],
        ),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 10,
          childAspectRatio: 2.6,
          children: [
            Stat(caption: 'MEMORY AVAILABLE', value: gibWords(node.memAvailableGb), delta: node.memTotalGb == null ? null : 'of ${gibWords(node.memTotalGb)}${node.memRequestsGb == null ? '' : ' · ${gibWords(node.memRequestsGb)} requested'}', accent: node.memoryPressure, size: 13),
            Stat(caption: 'DISK FREE', value: node.diskRead ? gibWords(node.diskFreeGb) : 'not read', delta: node.diskRead ? 'of ${gibWords(node.diskTotalGb)}' : null, accent: node.diskPressure, size: 13),
            Stat(caption: 'CPU ALLOCATABLE', value: cpu == null ? 'not read' : '${cpu == cpu.roundToDouble() ? cpu.round() : cpu.toStringAsFixed(1)} cores', size: 13),
            Stat(caption: 'LOCAL PATH', value: gibWords(node.localPathGb), size: 13),
          ],
        ),
        const PanelCaption('CONDITIONS'),
        Text(flags.isEmpty ? 'No pressure' : flags.join(' · '), style: TextStyle(fontSize: 11.5, color: flags.isEmpty ? colors.mutedInk : scheme.error)),
        const PanelCaption('TAINTS'),
        if (node.taints.isEmpty)
          Text('None', style: TextStyle(fontSize: 11.5, color: colors.mutedInk))
        else
          for (final (key, effect) in node.taints) Text('$key · $effect', style: GoogleFonts.ibmPlexMono(fontSize: 10.5)),
        const PanelCaption('NETWORK'),
        if (node.net.isEmpty)
          Text('Not read', style: TextStyle(fontSize: 11.5, color: colors.mutedInk))
        else
          for (final e in node.net.entries) Text('${e.key} · ${e.value}', style: GoogleFonts.ibmPlexMono(fontSize: 10.5)),
        if (node.alerting && !state.silenced.contains(node.id)) _NodeAlertBox(state: state, node: node),
      ],
    );
  }
}

/// The alerts whose node is `node:<name>`: the first chip, every sentence, acknowledge and
/// silence (the same as a service's alert box).
class _NodeAlertBox extends StatelessWidget {
  const _NodeAlertBox({required this.state, required this.node});
  final ConsoleState state;
  final K8sNode node;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool acked = state.acked.contains(node.id);
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(border: Border.all(color: scheme.primary), borderRadius: BorderRadius.circular(EstateShape.card)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          Text(node.alerts.first.$1, style: GoogleFonts.ibmPlexMono(fontSize: 9.5, fontWeight: FontWeight.w500, color: scheme.primary)),
          for (final (_, sentence) in node.alerts) Text(sentence, style: const TextStyle(fontSize: 11.5)),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              PaperButton(acked ? 'Acknowledged' : 'Acknowledge', onPressed: acked ? null : state.acknowledge),
              PaperButton('Silence 1h', onPressed: state.silence),
            ],
          ),
        ],
      ),
    );
  }
}

class _Tabs extends StatelessWidget {
  const _Tabs({required this.state});
  final ConsoleState state;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: 'Service detail',
      container: true,
      child: Row(
        children: [
          for (final tab in EstateTab.values)
            Expanded(
              child: Semantics(
              selected: state.etab == tab,
              child: InkWell(
                onTap: () => state.setTab(tab),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 30),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(border: Border(bottom: BorderSide(color: state.etab == tab ? scheme.onSurface : Colors.transparent, width: 2))),
                  alignment: Alignment.center,
                  child: FittedBox(fit: BoxFit.scaleDown, child: Text(tab.label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: state.etab == tab ? scheme.onSurface : context.estate.mutedInk))),
                ),
              ),
            ),
            ),
        ],
      ),
    );
  }
}

class _NowTab extends StatelessWidget {
  const _NowTab({required this.state, required this.node});
  final ConsoleState state;
  final ServiceNode node;

  @override
  Widget build(BuildContext context) {
    final Reading r = node.reading;
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final EstateColors colors = context.estate;
    final bool live = EstateData.isLive;
    final String vs = switch (state.compare) { Compare.none => '', Compare.yesterday => ' vs yday', Compare.week => ' vs last wk' };
    // The deltas are the board's; live history arrives with the store.
    String? delta(String d) => live || vs.isEmpty ? null : '$d$vs';
    final List<String> recent = [
      for (final d in EstateData.deploys) if (d.node == node.id && d.at <= state.t) 'T+${d.at.toString().padLeft(3, '0')} ${d.text}',
      for (final (at, text, id) in EstateData.events) if (id == node.id && at <= state.t) 'T+${at.toString().padLeft(3, '0')} $text',
    ];
    final MlWorkspace? ml = EstateData.ml;
    final LakeWorkspace? lake = EstateData.lake;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // An ml node: the Dagster workspace first, above the generic readings.
        if (ml != null && node.inMlNamespace) ...[MlWorkspaceSection(state: state, ml: ml), const SizedBox(height: 12)],
        // A datalake node: the lake (Garage) first, above the generic readings.
        if (lake != null && node.inLakeNamespace) ...[LakeSection(lake: lake), const SizedBox(height: 12)],
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 10,
          childAspectRatio: 2.6,
          children: [
            Stat(caption: 'THROUGHPUT', value: r.thrKnown ? '${r.thr >= 1000 ? '${(r.thr / 1000).toStringAsFixed(1)}k' : r.thr.round()}/s' : '—', delta: r.thrKnown ? delta('+12%') : 'not measured'),
            Stat(caption: 'P99 LATENCY', value: r.p99Known ? '${r.p99} ms' : '—', delta: r.p99Known ? delta('+38%') : 'not measured', accent: r.p99Bad && node.type != 'DATA PLATFORM'),
            Stat(caption: 'ERRORS', value: r.errKnown ? '${r.err.toStringAsFixed(1)} %' : '—', delta: r.errKnown ? delta('+2.9pp') : 'not measured', accent: r.errBad),
            Stat(caption: 'SATURATION', value: r.satKnown ? '${(r.sat * 100).round()} %' : '—', delta: r.satKnown ? delta('+21pp') : 'not measured', accent: r.satBad),
          ],
        ),
        const PanelCaption('UPSTREAM · DOWNSTREAM'),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final id in EstateData.upstream(node.id)) LinkChip('↑ ${EstateData.node(id).name}', onPressed: () => state.select(id)),
            for (final id in EstateData.downstream(node.id)) LinkChip('↓ ${EstateData.node(id).name}', onPressed: () => state.select(id)),
          ],
        ),
        const PanelCaption('RECENT CHANGES'),
        // Live: the workload's last two events (newest first as served), Warnings in the accent.
        if (live)
          if (state.detail case final WorkloadDetail d when d.events.isNotEmpty)
            for (final e in d.events.take(2)) Text(e.line, style: GoogleFonts.ibmPlexMono(fontSize: 10.5, color: e.warning ? scheme.primary : scheme.onSurface), maxLines: 2, overflow: TextOverflow.ellipsis)
          else
            Text(node.workload != null && state.detail == null && state.detailError == null ? 'Reading events…' : 'No events in the last tick', style: TextStyle(fontSize: 11.5, color: colors.mutedInk))
        else if (recent.isEmpty)
          Text('No changes in this window.', style: TextStyle(fontSize: 11.5, color: colors.mutedInk))
        else
          for (final line in recent.reversed.take(2)) Text(line, style: GoogleFonts.ibmPlexMono(fontSize: 10.5)),
        const SizedBox(height: 8),
        Row(
          spacing: 8,
          children: [
            // Live, the editor reads pod logs, so a node without a workload has none to show.
            // a visitor never reads a log (the visitor's account has no pods/log anywhere)
            if (!state.visitor) InkButton(state.logs ? 'Hide logs' : 'Logs', onPressed: live && node.workload == null ? null : state.toggleLogs),
            // Traces: the board's toast; nothing traces the live estate yet.
            if (!live) TextButton(onPressed: () => state.showToast('Opened traces for ${node.name} (simulated)'), child: const Text('Traces ↗')),
          ],
        ),
      ],
    );
  }
}

class _SloTab extends StatelessWidget {
  const _SloTab({required this.state, required this.node});
  final ConsoleState state;
  final ServiceNode node;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final EstateColors colors = context.estate;
    final bool measured = node.slo.measured;
    final bool live = EstateData.isLive;
    // Live, only a measured budget shows; the board's budgets and chart are invented.
    if (live && !measured) return Text('Not measured', style: TextStyle(fontSize: 12.5, color: colors.mutedInk));
    final double budget = measured ? node.slo.budgetLeft! : node.id == 'api' ? 0.44 : node.alerting ? 0.28 : 0.86;
    final double burn = measured ? (node.slo.burn ?? 0) : node.id == 'api' ? 3.2 : node.alerting ? 2.4 : 0.6;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const PanelCaption('OBJECTIVE', top: 0),
        Text(node.slo.objective, style: const TextStyle(fontSize: 12.5)),
        const PanelCaption('ERROR BUDGET LEFT · 30 DAYS'),
        Row(
          spacing: 8,
          children: [
            Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(EstateShape.bar), child: LinearProgressIndicator(value: budget, minHeight: 10, backgroundColor: colors.quiet, color: budget < 0.3 ? scheme.primary : scheme.onSurface))),
            Text('${(budget * 100).round()}%', style: GoogleFonts.ibmPlexMono(fontSize: 12, fontWeight: FontWeight.w500, color: budget < 0.3 ? scheme.primary : scheme.onSurface)),
          ],
        ),
        const SizedBox(height: 6),
        Text(burn > 1 ? 'Burning ${burn.toStringAsFixed(1)}× the allowed rate' : 'Burning slower than allowed', style: TextStyle(fontSize: 12, color: burn > 2 ? scheme.primary : scheme.onSurface)),
        Text(burn > 1 ? 'At this rate the 30-day budget is gone in ${(budget * 720 / burn).round()} h.' : 'Within budget for the month.', style: TextStyle(fontSize: 11.5, color: colors.mutedInk)),
        if (live)
          PanelCaption('BUDGET AND BURN FROM PROMETHEUS · THE ERROR CURVE ARRIVES WITH THE STORE', top: 8)
        else ...[
          const SizedBox(height: 8),
          SizedBox(height: 34, child: CustomPaint(size: const Size(300, 34), painter: _ErrorChart(ink: scheme.onSurface, accent: scheme.primary, grey: const Color(0xFF9A958B), alerting: node.alerting))),
          const PanelCaption('ERRORS TODAY · DASHED LINE IS THE ALLOWED RATE', top: 4),
        ],
      ],
    );
  }
}

class _ErrorChart extends CustomPainter {
  const _ErrorChart({required this.ink, required this.accent, required this.grey, required this.alerting});
  final Color ink;
  final Color accent;
  final Color grey;
  final bool alerting;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint allowed = Paint()..color = grey..strokeWidth = 1;
    for (double x = 0; x < size.width; x += 6) {
      canvas.drawLine(Offset(x, size.height * 0.6), Offset(x + 3, size.height * 0.6), allowed);
    }
    final Path line = Path()..moveTo(0, size.height * 0.8);
    for (int i = 1; i <= 30; i++) {
      final double x = size.width * i / 30;
      final double bump = alerting && i > 18 ? (i - 18) * 2.2 : 0;
      line.lineTo(x, (size.height * 0.8 - bump - (i % 3) * 1.5).clamp(2, size.height - 2));
    }
    canvas.drawPath(line, Paint()..color = alerting ? accent : ink..style = PaintingStyle.stroke..strokeWidth = 1.4);
  }

  @override
  bool shouldRepaint(covariant _ErrorChart old) => old.alerting != alerting;
}

class _ReachTab extends StatelessWidget {
  const _ReachTab({required this.state, required this.node});
  final ConsoleState state;
  final ServiceNode node;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final EstateColors colors = context.estate;
    // The board's Azure rules; the cluster's network policies are not read yet.
    if (EstateData.isLive) return Text('Not available for live data yet', style: TextStyle(fontSize: 12.5, color: colors.mutedInk));
    final (bool ok, String reason) = EstateData.reach(node.id, state.reachTo);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 6,
          children: [
            Text('Can ${node.name} reach', style: const TextStyle(fontSize: 12.5)),
            DropdownMenu<String>(
              width: 170,
              initialSelection: state.reachTo,
              requestFocusOnTap: false,
              textStyle: const TextStyle(fontSize: 12),
              dropdownMenuEntries: [
                const DropdownMenuEntry(value: 'internet', label: 'the internet'),
                for (final n in EstateData.nodes) if (n.id != node.id) DropdownMenuEntry(value: n.id, label: n.name),
              ],
              onSelected: (v) => v == null ? null : state.setReachTo(v),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          spacing: 10,
          children: [
            Text(ok ? 'YES' : 'NO', style: GoogleFonts.ibmPlexMono(fontSize: 22, fontWeight: FontWeight.w500, color: ok ? scheme.onSurface : scheme.primary)),
            Expanded(child: Text(reason, style: const TextStyle(fontSize: 12))),
          ],
        ),
        const SizedBox(height: 8),
        Text('Evaluated against NSG rules, routes, firewall and private endpoints. The path is drawn on the map.', style: TextStyle(fontSize: 11, color: colors.mutedInk)),
      ],
    );
  }
}

class _AccessTab extends StatelessWidget {
  const _AccessTab({required this.state, required this.node});
  final ConsoleState state;
  final ServiceNode node;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final EstateColors colors = context.estate;
    // The board's principals; the live estate reads only the lab's Access list (on the edge).
    if (EstateData.isLive) return Text('No principals read', style: TextStyle(fontSize: 12.5, color: colors.mutedInk));
    final principals = EstateData.principals;
    final (String who, String kind, String role, String via, String used, String? flag) = principals[state.principal];
    final bool risky = flag != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('${principals.length - 1} principals can change ${node.name}; 2 look risky.', style: const TextStyle(fontSize: 12.5)),
        const SizedBox(height: 6),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 150),
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final (i, (w, k, r, v, u, f)) in principals.indexed)
                Semantics(
                  selected: state.principal == i,
                  child: InkWell(
                    onTap: () => state.setPrincipal(i),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
                      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: colors.quiet)), color: state.principal == i ? scheme.primary.withValues(alpha: 0.05) : null),
                      child: Row(
                        children: [
                          Expanded(child: Text('$w · $k', style: const TextStyle(fontSize: 11.5))),
                          if (f != null) Text(f, style: GoogleFonts.ibmPlexMono(fontSize: 8.5, fontWeight: FontWeight.w500, color: scheme.primary)),
                          const SizedBox(width: 6),
                          Text('$r · $v · used $u', style: TextStyle(fontSize: 10, color: colors.mutedInk)),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        PanelCaption('WHY ${who.toUpperCase()} HAS IT'),
        Text('$role  →  $via  →  ${kind == 'GROUP' ? 'group membership' : 'direct assignment'}', style: GoogleFonts.ibmPlexMono(fontSize: 10.5)),
        if (role != 'Reader') ...[
          const SizedBox(height: 8),
          Row(
            spacing: 6,
            children: [
              PaperButton('Remove access', onPressed: () => state.addChange(_accessChange(state, 'Remove $role for $who on ${via.split(' ·').first}'))),
              PaperButton('Make just-in-time', onPressed: () => state.addChange(_accessChange(state, 'Make just-in-time: $role for $who on ${via.split(' ·').first}'))),
            ],
          ),
          if (risky) Padding(padding: const EdgeInsets.only(top: 6), child: Text('$flag access. Both buttons open a pull request.', style: TextStyle(fontSize: 10.5, color: colors.mutedInk))),
        ],
      ],
    );
  }

  Change _accessChange(ConsoleState state, String title) => Change(
        pr: state.nextPr,
        title: title,
        status: ChangeStatus.awaiting,
        approvedN: 0,
        approvers: 1,
        files: 1,
        add: 4,
        del: 4,
        by: 'you',
        checks: const [('terraform plan', true, null), ('plan: 0 to add, 1 to change', true, null)],
        why: 'Access change: one approver from the owning team.',
        stages: const [Stage('DEV', 0, 'waiting'), Stage('PROD', 0, 'waiting')],
        file: 'identity/roles/sub-prod.tf',
      );
}

class _RunbookTab extends StatelessWidget {
  const _RunbookTab({required this.state, required this.node});
  final ConsoleState state;
  final ServiceNode node;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final EstateColors colors = context.estate;
    final bool live = EstateData.isLive;
    if (live && node.runbook.isEmpty) return Text('No runbook for this node', style: TextStyle(fontSize: 12.5, color: colors.mutedInk));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, RunbookStep(:step, :kind, :action)) in node.runbook.indexed)
          Container(
            constraints: const BoxConstraints(minHeight: 40),
            padding: const EdgeInsets.symmetric(vertical: 4),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: colors.quiet))),
            child: Row(
              children: [
                SizedBox(width: 18, child: Text('${i + 1}', style: GoogleFonts.ibmPlexMono(fontSize: 10, color: colors.mutedInk))),
                Expanded(child: Text(step, style: const TextStyle(fontSize: 12))),
                Text(kind, style: GoogleFonts.ibmPlexMono(fontSize: 8.5, fontWeight: FontWeight.w500, color: kind == 'ACTION' ? scheme.primary : colors.mutedInk)),
                // Live: a READ step opens the pods table; an ACTION or PR step pre-fills the Actions
                // block with its kind (restart through the operator, scale and roll back as PRs).
                if (live) ...[
                  if (kind == 'READ') ...[
                    const SizedBox(width: 6),
                    PaperButton('Show pods and events', onPressed: () => state.showFleet(node.id)),
                  ] else if (action != null && ConsoleState.actionLabels.containsKey(action)) ...[
                    const SizedBox(width: 6),
                    PaperButton(kind == 'PR' ? 'Open PR' : 'Dry run', onPressed: () => state.pickAction(action)),
                  ],
                ] else ...[
                  const SizedBox(width: 6),
                  switch (kind) {
                    'READ' => PaperButton('Run', onPressed: () => state.showToast('$step · ran now, audited (simulated)')),
                    'ACTION' => PaperButton('Dry run', onPressed: () => state.pickAction(step)),
                    'PR' => PaperButton('Open PR', onPressed: () => state.addChange(Change(pr: state.nextPr, title: step, status: ChangeStatus.awaiting, approvedN: 0, approvers: 1, files: 1, add: 2, del: 1, by: 'you', checks: const [('terraform plan', true, null), ('plan: 0 to add, 1 to change', true, null)], why: 'Runbook change: one approver.', stages: const [Stage('DEV', 0, 'waiting'), Stage('PROD', 0, 'waiting')], target: node.id))),
                    _ => PaperButton('Page', onPressed: () => state.showToast('Paged · $step (simulated)')),
                  },
                ],
              ],
            ),
          ),
        if (live) Padding(padding: const EdgeInsets.only(top: 8), child: Text('READ steps open the pods table. ACTION steps run through the operator after a dry run; PR steps open pull requests to quantlay-infra. Every step is audited.', style: TextStyle(fontSize: 10.5, color: colors.mutedInk))),
      ],
    );
  }
}

class _AlertBox extends StatelessWidget {
  const _AlertBox({required this.state, required this.node});
  final ConsoleState state;
  final ServiceNode node;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool acked = state.acked.contains(node.id);
    final bool assigned = state.assigned.contains(node.id);
    final Color ember = EstateTokens.accents['ember']!;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(border: Border.all(color: scheme.primary), borderRadius: BorderRadius.circular(EstateShape.card)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          Text('${node.alerts.first.$1}${assigned ? ' · ASSIGNED TO YOU' : ''}', style: GoogleFonts.ibmPlexMono(fontSize: 9.5, fontWeight: FontWeight.w500, color: scheme.primary)),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              PaperButton(acked ? 'Acknowledged' : 'Acknowledge', onPressed: acked ? null : state.acknowledge),
              PaperButton('Silence 1h', onPressed: state.silence),
              // Assign, incidents, paging and the postmortem are the board's; live they wait for the operator.
              if (!EstateData.isLive) ...[
                PaperButton(assigned ? 'Assigned' : 'Assign to me', onPressed: assigned ? null : state.assign),
                state.incident == null
                    ? OutlinedButton(onPressed: state.declareIncident, style: OutlinedButton.styleFrom(minimumSize: const Size(0, 30), side: BorderSide(color: ember), foregroundColor: ember, textStyle: const TextStyle(fontSize: 11.5)), child: const Text('Declare incident'))
                    : FilledButton(onPressed: null, style: FilledButton.styleFrom(disabledBackgroundColor: ember, disabledForegroundColor: Colors.white, minimumSize: const Size(0, 30), textStyle: GoogleFonts.ibmPlexMono(fontSize: 10, fontWeight: FontWeight.w500)), child: Text('INCIDENT #${state.incident} · SEV 2')),
                PaperButton('Page M. Chen', onPressed: () => state.showToast('Paged M. Chen (simulated)')),
                PaperButton('Draft postmortem', onPressed: state.openPostmortem),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions({required this.state, required this.node});
  final ConsoleState state;
  final ServiceNode node;

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final EstateColors colors = context.estate;
    // Live: the typed actions the node's runbook names, through the ops service (a server dry
    // run, then an approved execution or a pull request); the board's templates on the fixtures.
    if (state.visitor) return const _VisitorNote();
    if (EstateData.isLive) return _LiveActions(state: state, node: node);
    return ActionFooter(
      children: [
        Text('ACTIONS · CHANGES THE ESTATE', style: text.labelSmall!.copyWith(color: scheme.onSurface)),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 6,
          crossAxisSpacing: 6,
          childAspectRatio: 4.2,
          children: [
            for (final a in node.actions)
              Builder(builder: (context) {
                final bool admin = a == 'Fail over' || a == 'Reload rules';
                final String tip = state.whatIf ? 'Not available in what-if' : admin ? 'Needs Platform Admin' : '$a ${node.name}';
                return PaperButton(a, alignLeft: true, minHeight: 34, tooltip: tip, onPressed: (admin || state.whatIf) ? null : () => state.pickAction(a));
              }),
          ],
        ),
        Text(state.whatIf ? 'Actions are off in what-if mode.' : 'Every action shows a dry run, needs a change ticket, and is written to the audit log.', style: TextStyle(fontSize: 10.5, color: colors.mutedInk)),
        if (state.pendingAction != null)
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: const Color(0xFFF3F0EA), borderRadius: BorderRadius.circular(EstateShape.card)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [
                Text('DRY RUN', style: text.labelSmall),
                Text(EstateData.dryRun(node.name, state.pendingAction!, instances: node.instances), style: const TextStyle(fontSize: 12)),
                Text('Change ticket', style: TextStyle(fontSize: 11, color: colors.mutedInk)),
                SizedBox(
                  height: 32,
                  child: TextField(
                    onChanged: state.setTicket,
                    style: GoogleFonts.ibmPlexMono(fontSize: 12),
                    decoration: const InputDecoration(hintText: 'CHG-', isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 6)),
                  ),
                ),
                Row(spacing: 6, children: [InkButton('Confirm', onPressed: state.ticketValid ? state.confirmAction : null), PaperButton('Cancel', onPressed: state.cancelAction)]),
              ],
            ),
          ),
      ],
    );
  }
}

/// The live Actions block: only the kinds the runbook names (no Fail over), a reason and a CHG
/// ticket, replicas for a scale, a revision for a roll back; "Dry run" asks the service what it
/// would do, "Confirm" approves it (a receipt from the operator, or a pull request). The two
/// audit lines under the block come from `/ops/audit` for this workload.
class _LiveActions extends StatelessWidget {
  const _LiveActions({required this.state, required this.node});
  final ConsoleState state;
  final ServiceNode node;

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final EstateColors colors = context.estate;
    final List<String> kinds = state.actionKinds;
    final bool writer = state.writerEmail != null;
    final String? pending = state.pendingAction;
    final Ask? ask = state.pendingAsk;
    return ActionFooter(
      children: [
        Text('ACTIONS · CHANGES THE ESTATE', style: text.labelSmall!.copyWith(color: scheme.onSurface)),
        if (kinds.isEmpty)
          Text(node.workload == null ? 'No actions: nothing managed runs behind this node.' : 'No actions in this node’s runbook.', style: TextStyle(fontSize: 10.5, color: colors.mutedInk))
        else
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 6,
            crossAxisSpacing: 6,
            childAspectRatio: 4.2,
            children: [
              for (final k in kinds)
                PaperButton(
                  ConsoleState.actionLabels[k]!,
                  alignLeft: true,
                  minHeight: 34,
                  tooltip: k == 'restart' ? 'Rolling restart through the operator, after a dry run' : '${ConsoleState.actionLabels[k]} ${node.name}: a pull request to quantlay-infra, after a dry run',
                  onPressed: state.actionBusy ? null : () => state.pickAction(k),
                ),
            ],
          ),
        Text(
          writer ? 'Every action shows the service’s dry run, needs a reason and a change ticket, and is written to the audit log.' : 'Sign in through Cloudflare Access to act',
          style: TextStyle(fontSize: 10.5, color: writer ? colors.mutedInk : scheme.primary),
        ),
        if (pending != null)
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: const Color(0xFFF3F0EA), borderRadius: BorderRadius.circular(EstateShape.card)),
            child: ask == null ? _form(context, pending) : _dryRun(context, ask),
          ),
        if (state.auditRows.isNotEmpty) ...[
          const SizedBox(height: 2),
          for (final r in state.auditRows) Text(r.line, style: GoogleFonts.ibmPlexMono(fontSize: 9.5, color: colors.mutedInk), maxLines: 1, overflow: TextOverflow.ellipsis),
        ],
      ],
    );
  }

  /// Before the dry run: what the action needs.
  Widget _form(BuildContext context, String kind) {
    final TextTheme text = Theme.of(context).textTheme;
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final EstateColors colors = context.estate;
    final WorkloadDetail? detail = state.detail;
    final List<WorkloadRevision> earlier = detail?.earlierRevisions ?? const [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        Text('${ConsoleState.actionLabels[kind]!.toUpperCase()} · ${node.workload?.kind.toUpperCase() ?? ''} ${node.workload?.namespace ?? ''}/${node.workload?.name ?? node.name} · ${kind == 'restart' ? 'OPERATOR' : 'PULL REQUEST'}', style: text.labelSmall),
        if (kind == 'scale')
          Row(
            spacing: 6,
            children: [
              Text('Replicas', style: TextStyle(fontSize: 11, color: colors.mutedInk)),
              PaperButton('−', minHeight: 26, onPressed: (state.actionReplicas ?? 0) > 0 ? () => state.setActionReplicas((state.actionReplicas ?? 0) - 1) : null),
              Text('${state.actionReplicas ?? state.currentReplicas}', style: GoogleFonts.ibmPlexMono(fontSize: 13, fontWeight: FontWeight.w500)),
              PaperButton('+', minHeight: 26, onPressed: (state.actionReplicas ?? 0) < 20 ? () => state.setActionReplicas((state.actionReplicas ?? 0) + 1) : null),
              Text('from ${state.currentReplicas}', style: GoogleFonts.ibmPlexMono(fontSize: 10, color: colors.mutedInk)),
            ],
          ),
        if (kind == 'rollback')
          if (detail == null)
            Text(state.detailError ?? 'Reading revisions…', style: TextStyle(fontSize: 11, color: colors.mutedInk))
          else if (earlier.isEmpty)
            Text('No earlier revision to return to.', style: TextStyle(fontSize: 11, color: scheme.primary))
          else
            Row(
              spacing: 6,
              children: [
                Text('Back to', style: TextStyle(fontSize: 11, color: colors.mutedInk)),
                Expanded(
                  child: DropdownMenu<int>(
                    key: ValueKey('rev ${earlier.map((r) => r.revision).join(',')}'),
                    expandedInsets: EdgeInsets.zero,
                    initialSelection: state.actionRevision,
                    requestFocusOnTap: false,
                    textStyle: GoogleFonts.ibmPlexMono(fontSize: 11),
                    inputDecorationTheme: const InputDecorationTheme(isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 6), constraints: BoxConstraints.tightFor(height: 32)),
                    dropdownMenuEntries: [for (final r in earlier) DropdownMenuEntry(value: r.revision, label: r.words)],
                    onSelected: state.setActionRevision,
                  ),
                ),
              ],
            ),
        Text('Reason', style: TextStyle(fontSize: 11, color: colors.mutedInk)),
        SizedBox(
          height: 32,
          child: TextField(
            onChanged: state.setActionReason,
            style: const TextStyle(fontSize: 12),
            decoration: const InputDecoration(hintText: 'why this, now', isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 6)),
          ),
        ),
        Text('Change ticket', style: TextStyle(fontSize: 11, color: colors.mutedInk)),
        SizedBox(
          height: 32,
          child: TextField(
            onChanged: state.setTicket,
            style: GoogleFonts.ibmPlexMono(fontSize: 12),
            decoration: const InputDecoration(hintText: 'CHG-', isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 6)),
          ),
        ),
        if (state.actionError != null) Text(state.actionError!, style: TextStyle(fontSize: 11, color: scheme.primary)),
        Row(
          spacing: 6,
          children: [
            InkButton(state.actionBusy ? 'Asking…' : 'Dry run', onPressed: state.actionReady && !state.actionBusy ? state.proposeAction : null),
            PaperButton('Cancel', onPressed: state.actionBusy ? null : state.cancelAction),
          ],
        ),
      ],
    );
  }

  /// After the dry run: what the service would do, then Confirm or Cancel.
  Widget _dryRun(BuildContext context, Ask ask) {
    final TextTheme text = Theme.of(context).textTheme;
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final EstateColors colors = context.estate;
    final DryRun? d = ask.dryRun;
    final bool writer = state.writerEmail != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        Text('DRY RUN${d?.risk == null ? '' : ' · RISK ${d!.risk!.toUpperCase()}'} · ${ask.path == 'pr' ? 'PULL REQUEST' : 'OPERATOR'} · ${ask.ticket}', style: text.labelSmall!.copyWith(color: d?.risk == 'high' ? scheme.primary : null)),
        Text(d?.summary ?? ask.request, style: const TextStyle(fontSize: 12)),
        for (final line in d?.lines ?? const <String>[]) Text(line, style: GoogleFonts.ibmPlexMono(fontSize: 10, color: colors.mutedInk)),
        if (d?.flux != null) Text(d!.flux!, style: TextStyle(fontSize: 10.5, color: colors.mutedInk)),
        if (d?.expectedMinutes != null) Text('About ${d!.expectedMinutes} min.', style: TextStyle(fontSize: 10.5, color: colors.mutedInk)),
        if (!writer) Text('Sign in through Cloudflare Access to act', style: TextStyle(fontSize: 11, color: scheme.primary)),
        if (state.actionError != null) Text(state.actionError!, style: TextStyle(fontSize: 11, color: scheme.primary)),
        Row(
          spacing: 6,
          children: [
            InkButton(state.actionBusy ? 'Working…' : 'Confirm', onPressed: writer && !state.actionBusy ? () => state.approveAsk(ask.id) : null),
            PaperButton('Cancel', onPressed: state.actionBusy ? null : state.cancelAction),
          ],
        ),
      ],
    );
  }
}

/// Who can open lab.quantlay.world: the emails on the Cloudflare Access policy, read from and
/// written to Cloudflare through the ops service. Nothing is kept here; the log carries counts.
class _LabAccess extends StatefulWidget {
  const _LabAccess();

  @override
  State<_LabAccess> createState() => _LabAccessState();
}

class _LabAccessState extends State<_LabAccess> {
  final OpsApi _api = const OpsApi(EstateConfig.estateUrl);
  final TextEditingController _input = TextEditingController();
  List<String> _emails = const [];
  String? _error;
  bool _busy = false;
  bool _revoke = true;
  int _seenTick = -1;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  /// Runs one call against the service; true when it answered (the list then holds its answer).
  Future<bool> _run(Future<Map<String, dynamic>> Function() call) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final Map<String, dynamic> out = await call();
      if (mounted) setState(() => _emails = [for (final e in (out['emails'] as List? ?? const [])) e.toString()]);
      return true;
    } catch (error) {
      if (mounted) setState(() => _error = error.toString().replaceFirst('Bad state: ', ''));
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _load() => _run(_api.labAccess);

  Future<void> _add() async {
    final List<String> emails = _input.text.split(RegExp(r'[,\s]+')).where((e) => e.isNotEmpty).toList();
    if (emails.isEmpty) return;
    if (await _run(() => _api.addEmails(emails))) _input.clear();
  }

  Future<void> _remove(ConsoleState state, String email) async {
    if (await _run(() => _api.removeEmail(email, revoke: _revoke))) state.showToast('Removed · ${_emails.length} can open the lab');
  }

  /// The list follows the poll: every new estate tick reloads it.
  void _followPoll(ConsoleState state) {
    final int tick = state.live?.ticks ?? 0;
    if (tick == _seenTick) return;
    final bool first = _seenTick < 0;
    _seenTick = tick;
    if (!first && !_busy) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _load() : null);
  }

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final EstateColors colors = context.estate;
    _followPoll(state);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('${_emails.length} people can open lab.quantlay.world.', style: const TextStyle(fontSize: 12.5)),
        Text('Cloudflare holds the list; nothing is kept here.', style: TextStyle(fontSize: 10.5, color: colors.mutedInk)),
        const SizedBox(height: 6),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 180),
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final e in _emails)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 4),
                  decoration: BoxDecoration(border: Border(bottom: BorderSide(color: colors.quiet))),
                  child: Row(
                    children: [
                      Expanded(child: Text(e, style: GoogleFonts.ibmPlexMono(fontSize: 10.5))),
                      TextButton(
                        onPressed: _busy || _emails.length <= 1 ? null : () => _remove(state, e),
                        style: TextButton.styleFrom(minimumSize: const Size(0, 26), padding: const EdgeInsets.symmetric(horizontal: 6), textStyle: const TextStyle(fontSize: 11)),
                        child: const Text('Remove'),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const PanelCaption('ADD · EMAILS, COMMA OR SPACE SEPARATED'),
        SizedBox(
          height: 34,
          child: TextField(
            controller: _input,
            onSubmitted: (_) => _add(),
            style: GoogleFonts.ibmPlexMono(fontSize: 11.5),
            decoration: const InputDecoration(hintText: 'name@example.com', isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 6)),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          spacing: 8,
          children: [
            InkButton('Add to the lab', minHeight: 30, onPressed: _busy ? null : _add),
            Expanded(
              child: Row(
                children: [
                  SizedBox(width: 24, height: 24, child: Checkbox(value: _revoke, onChanged: (v) => setState(() => _revoke = v ?? true), visualDensity: VisualDensity.compact, activeColor: scheme.onSurface)),
                  const SizedBox(width: 4),
                  Expanded(child: Text('revoke sessions on removal', style: TextStyle(fontSize: 10.5, color: colors.mutedInk))),
                ],
              ),
            ),
          ],
        ),
        if (_error != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_error!, style: TextStyle(fontSize: 11, color: scheme.primary))),
        const SizedBox(height: 6),
        Text('Adds merge into the list on Cloudflare; a removal takes effect at once when sessions are revoked, else within 24 h. Owner-only surface.', style: TextStyle(fontSize: 10.5, color: colors.mutedInk)),
      ],
    );
  }
}

/// In place of the actions, for a visitor: why there are none.
class _VisitorNote extends StatelessWidget {
  const _VisitorNote();

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    final EstateColors colors = context.estate;
    return ActionFooter(
      children: [
        Text('READ-ONLY · A VISITOR’S VIEW', style: text.labelSmall),
        Text('Restarts, scaling and deploys belong to the owner, through pull requests. You read this service as estate-visitor: states and counts, never its logs, secrets or settings.',
            style: TextStyle(fontSize: 11, color: colors.mutedInk, height: 1.4)),
      ],
    );
  }
}

/// One of a kind, in words: "Containers" → "container", "Registries" → "registry".
String singular(String type) {
  final String t = type.toLowerCase().trim();
  if (t.endsWith('ies') && t.length > 3) return '${t.substring(0, t.length - 3)}y';
  if (t.endsWith('s') && !t.endsWith('ss')) return t.substring(0, t.length - 1);
  return t;
}
