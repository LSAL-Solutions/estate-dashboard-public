import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/estate_theme.dart';
import '../console_state.dart';
import '../model/deploy_form.dart';

/// Deploy a service: into an existing namespace or a new one, isolated from the others, named on
/// the house LAN if it should be reached there. The form fills one blueprint; Preview asks the ops
/// service what it would do (its refusals in words, or every file of the pull request); Open pull
/// request commits exactly that, and the console follows it to the running service.
/// Docked right like the quick changes, 440 wide, a 2 px ink rule on its left.
class DeploySheet extends StatefulWidget {
  const DeploySheet({super.key});

  @override
  State<DeploySheet> createState() => _DeploySheetState();
}

class _DeploySheetState extends State<DeploySheet> {
  final Map<String, TextEditingController> _text = {};

  /// One controller per field, seeded once from the draft, so typing never resets the cursor.
  TextEditingController _c(String key, String initial) => _text.putIfAbsent(key, () => TextEditingController(text: initial));

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final DeployDraft d = state.deployDraft;
    final DeployPlan? plan = state.deployPlan;
    final DeployOptions? options = state.deployOptions;
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final EstateColors colors = context.estate;
    final TextTheme text = Theme.of(context).textTheme;
    final TextStyle mono = GoogleFonts.ibmPlexMono(fontSize: 10, color: scheme.onSurface);
    final List<DeployNode> nodes = [for (final n in options?.nodes ?? const <DeployNode>[]) if (n.schedulable) n];
    final DeployNode? lanNode = nodes.where((n) => n.name == (plan?.node ?? d.node)).firstOrNull;

    Widget caption(String words) => Padding(padding: const EdgeInsets.only(top: 12, bottom: 4), child: Text(words, style: text.labelSmall));
    Widget field(String key, String label, String initial, ValueChanged<String> onChanged, {String? hint, bool mono = false, int lines = 1, double? width, bool keepsPlan = false}) => SizedBox(
          width: width,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: TextField(
              controller: _c(key, initial),
              onChanged: (v) => state.editDeploy((_) => onChanged(v), keepsPlan: keepsPlan),
              minLines: lines,
              maxLines: lines,
              style: mono ? GoogleFonts.ibmPlexMono(fontSize: 11.5) : const TextStyle(fontSize: 12.5),
              decoration: InputDecoration(labelText: label, hintText: hint, isDense: true, contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9)),
            ),
          ),
        );
    int? number(String v) => int.tryParse(v.trim());

    return Semantics(
      label: 'Deploy a service',
      container: true,
      child: Container(
        width: 440,
        decoration: BoxDecoration(color: colors.ground, border: Border(left: BorderSide(color: scheme.onSurface, width: 2))),
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text('Deploy a service', style: GoogleFonts.newsreader(fontSize: 20, fontWeight: FontWeight.w500, color: scheme.onSurface))),
                OutlinedButton(onPressed: state.closeDeployForm, style: OutlinedButton.styleFrom(side: BorderSide(color: colors.border)), child: const Text('Cancel')),
              ],
            ),
            Text('One pull request to quantlay-infra; Flux deploys it when you merge.', style: TextStyle(fontSize: 11, color: colors.mutedInk)),
            Expanded(
              child: ListView(
                children: [
                  // ---- where ----
                  caption('WHERE'),
                  SegmentedButton<bool>(
                    segments: const [ButtonSegment(value: false, label: Text('Existing namespace')), ButtonSegment(value: true, label: Text('New namespace'))],
                    selected: {d.newNamespace},
                    showSelectedIcon: false,
                    onSelectionChanged: (s) => state.editDeploy((x) {
                      x.newNamespace = s.first;
                      x.namespace = '';
                      _text.remove('ns')?.dispose();
                    }),
                  ),
                  const SizedBox(height: 8),
                  if (d.newNamespace)
                    field('ns', 'Namespace name', d.namespace, (v) => d.namespace = v.trim(), hint: 'lowercase, digits and -')
                  else
                    DropdownMenu<String>(
                      key: const ValueKey('deploy-namespace'),
                      width: 400,
                      label: const Text('Namespace'),
                      initialSelection: d.namespace.isEmpty ? null : d.namespace,
                      dropdownMenuEntries: [for (final n in options?.namespaces ?? const <String>[]) DropdownMenuEntry(value: n, label: n)],
                      onSelected: (v) => state.editDeploy((x) => x.namespace = v ?? ''),
                    ),
                  // ---- what ----
                  caption('WHAT'),
                  field('name', 'Service name', d.name, (v) => d.name = v.trim(), hint: 'whoami'),
                  field('image', 'Image', d.image, (v) => d.image = v.trim(), hint: 'traefik/whoami:v1.10 · ghcr.io/owner/app:tag', mono: true),
                  for (final (i, p) in d.ports.indexed)
                    Row(
                      spacing: 6,
                      children: [
                        Expanded(child: field('port-name-$i', 'Port name', p.name, (v) => p.name = v.trim())),
                        Expanded(child: field('port-$i', 'Port', '${p.port}', (v) => p.port = number(v) ?? p.port)),
                        if (d.lan) Expanded(child: field('host-$i', 'LAN port', p.hostPort == null ? '' : '${p.hostPort}', (v) => p.hostPort = number(v), hint: '${p.port}')),
                        IconButton(tooltip: 'Remove the port', onPressed: () => state.editDeploy((x) => x.ports.removeAt(i)), icon: const Icon(Icons.close, size: 16)),
                      ],
                    ),
                  Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: () => state.editDeploy((x) => x.ports.add(DraftPort(name: 'port${x.ports.length + 1}'))), icon: const Icon(Icons.add, size: 16), label: const Text('Port'))),
                  field('health', 'Health path (HTTP)', d.health, (v) => d.health = v.trim(), hint: '/health'),
                  Row(
                    children: [
                      Text('Size', style: TextStyle(fontSize: 12, color: colors.mutedInk)),
                      const SizedBox(width: 10),
                      SegmentedButton<String>(
                        segments: const [ButtonSegment(value: 'S', label: Text('S')), ButtonSegment(value: 'M', label: Text('M')), ButtonSegment(value: 'L', label: Text('L'))],
                        selected: {d.size},
                        showSelectedIcon: false,
                        onSelectionChanged: (s) => state.editDeploy((x) => x.size = s.first),
                      ),
                      const SizedBox(width: 10),
                      Expanded(child: Text(switch (d.size) { 'S' => '64 Mi · up to 512 Mi', 'M' => '256 Mi · up to 2 Gi', _ => '1 Gi · up to 8 Gi' }, style: TextStyle(fontSize: 11, color: colors.mutedInk))),
                    ],
                  ),
                  const SizedBox(height: 8),
                  DropdownMenu<String>(
                    key: const ValueKey('deploy-node'),
                    width: 400,
                    label: const Text('Node'),
                    initialSelection: d.node ?? '',
                    dropdownMenuEntries: [
                      const DropdownMenuEntry(value: '', label: 'Any node that runs the image'),
                      for (final n in nodes) DropdownMenuEntry(value: n.name, label: '${n.name} · ${n.arch ?? '?'}${n.lanIp == null ? '' : ' · ${n.lanIp}'}'),
                    ],
                    onSelected: (v) => state.editDeploy((x) => x.node = (v == null || v.isEmpty) ? null : v),
                  ),
                  const SizedBox(height: 8),
                  for (final (i, v) in d.volumes.indexed)
                    Row(
                      spacing: 6,
                      children: [
                        Expanded(child: field('vol-name-$i', 'Volume', v.name, (s) => v.name = s.trim())),
                        Expanded(flex: 2, child: field('vol-path-$i', 'Mount path', v.mountPath, (s) => v.mountPath = s.trim(), mono: true)),
                        Expanded(child: field('vol-size-$i', 'Gi', '${v.sizeGi}', (s) => v.sizeGi = number(s) ?? v.sizeGi)),
                        IconButton(tooltip: 'Remove the volume', onPressed: () => state.editDeploy((x) => x.volumes.removeAt(i)), icon: const Icon(Icons.close, size: 16)),
                      ],
                    ),
                  Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: () => state.editDeploy((x) => x.volumes.add(DraftVolume(name: 'data${x.volumes.isEmpty ? '' : x.volumes.length + 1}'))), icon: const Icon(Icons.add, size: 16), label: const Text('Volume (kept when the service is removed)'))),
                  field('env', 'Environment (KEY=value per line)', d.env.entries.map((e) => '${e.key}=${e.value}').join('\n'), (v) {
                    d.env
                      ..clear()
                      ..addEntries([for (final line in v.split('\n')) if (line.contains('=')) MapEntry(line.substring(0, line.indexOf('=')).trim(), line.substring(line.indexOf('=') + 1))]);
                  }, mono: true, lines: 3, hint: 'TZ=America/New_York'),
                  field('secrets', 'Secrets (names; values go in OpenBao)', d.secrets.join(', '), (v) {
                    d.secrets
                      ..clear()
                      ..addAll([for (final s in v.split(',')) if (s.trim().isNotEmpty) s.trim().toUpperCase()]);
                  }, hint: 'API_KEY, DB_PASSWORD'),
                  // ---- reach ----
                  caption('REACH'),
                  SegmentedButton<bool>(
                    segments: const [ButtonSegment(value: false, label: Text('Inside the cluster')), ButtonSegment(value: true, label: Text('The house LAN · .home'))],
                    selected: {d.lan},
                    showSelectedIcon: false,
                    onSelectionChanged: (s) => state.editDeploy((x) => x.lan = s.first),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      d.lan
                          ? 'http://${d.name.isEmpty ? '<name>' : d.name}.home → ${lanNode?.lanIp ?? 'the node\'s LAN address'}, from ${options?.lanCidr ?? 'the LAN'} only'
                          : '${d.name.isEmpty ? '<name>' : d.name}.${d.namespace.isEmpty ? '<namespace>' : d.namespace}.svc.cluster.local',
                      style: GoogleFonts.ibmPlexMono(fontSize: 10, color: colors.mutedInk),
                    ),
                  ),
                  // ---- isolation ----
                  caption('ISOLATION'),
                  for (final line in const ['Nothing in or out by default', 'DNS (cluster DNS)', 'The kubelet\'s health probes', 'Its own namespace\'s pods', 'The console and Prometheus, on its ports'])
                    Text('✓ $line', style: TextStyle(fontSize: 11.5, color: colors.mutedInk)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      FilterChip(label: const Text('The internet · HTTPS'), selected: d.internet, onSelected: (v) => state.editDeploy((x) => x.internet = v)),
                      FilterChip(
                        label: const Text('Host network · no isolation'),
                        tooltip: 'The node\'s own network, for discovery by broadcast (Roon). No policy can fence it, so the service refuses it.',
                        selected: d.hostNetwork,
                        onSelected: (v) => state.editDeploy((x) => x.hostNetwork = v),
                      ),
                      for (final t in d.talksTo)
                        InputChip(label: Text('${t.namespace}/${t.service}:${t.port}'), onDeleted: () => state.editDeploy((x) => x.talksTo.remove(t))),
                      if ((options?.services ?? const []).isNotEmpty)
                        MenuAnchor(
                          menuChildren: [
                            for (final s in options!.services)
                              MenuItemButton(
                                onPressed: () => state.editDeploy((x) => x.talksTo.add(DraftTalk(namespace: s.split('/').first, service: s.split('/').last, port: 80))),
                                child: Text(s, style: const TextStyle(fontSize: 12)),
                              ),
                          ],
                          builder: (context, controller, _) => ActionChip(avatar: const Icon(Icons.add, size: 16), label: const Text('Talks to…'), onPressed: () => controller.isOpen ? controller.close() : controller.open()),
                        ),
                    ],
                  ),
                  // ---- why ----
                  caption('WHY'),
                  field('reason', 'Reason', d.reason, (v) => d.reason = v, hint: 'why this, now', keepsPlan: true),
                  field('ticket', 'Change ticket', d.ticket, (v) => d.ticket = v, hint: 'CHG-', keepsPlan: true),
                  const SizedBox(height: 6),
                  FilledButton.tonal(
                    onPressed: d.previewable && !state.deployBusy ? state.previewDeploy : null,
                    child: Text(state.deployBusy && plan == null ? 'Checking…' : 'Preview'),
                  ),
                  if (state.deployError != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(state.deployError!, style: TextStyle(fontSize: 11.5, color: scheme.primary))),
                  if (plan != null) ..._plan(context, state, plan, mono),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _plan(BuildContext context, ConsoleState state, DeployPlan plan, TextStyle mono) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final EstateColors colors = context.estate;
    final TextTheme text = Theme.of(context).textTheme;
    if (plan.refused) {
      return [
        Padding(padding: const EdgeInsets.only(top: 12, bottom: 4), child: Text('CAN\'T DEPLOY THIS HERE', style: text.labelSmall!.copyWith(color: scheme.primary))),
        for (final r in plan.refusals)
          Padding(
            key: ValueKey('refusal:${r.code}'),
            padding: const EdgeInsets.only(bottom: 4),
            child: Text.rich(TextSpan(children: [
              TextSpan(text: '${r.code.replaceAll('_', ' ').toLowerCase()} · ', style: GoogleFonts.ibmPlexMono(fontSize: 10, fontWeight: FontWeight.w500, color: scheme.primary)),
              TextSpan(text: r.detail, style: TextStyle(fontSize: 11.5, color: scheme.onSurface)),
            ])),
          ),
      ];
    }
    final String? shown = state.deployFile;
    final bool writer = state.writerEmail != null;
    return [
      Padding(padding: const EdgeInsets.only(top: 12, bottom: 4), child: Text('PREVIEW · RISK ${plan.risk.toUpperCase()} · ${plan.files.length} FILE${plan.files.length == 1 ? '' : 'S'}', style: text.labelSmall)),
      Text(plan.summary, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500)),
      for (final line in plan.lines.where((l) => !l.startsWith('add ') && !l.startsWith('edit '))) Text(line, style: GoogleFonts.ibmPlexMono(fontSize: 9.5, color: colors.mutedInk)),
      for (final w in plan.warnings) Padding(padding: const EdgeInsets.only(top: 2), child: Text('! $w', style: TextStyle(fontSize: 11, color: scheme.primary))),
      const SizedBox(height: 6),
      for (final path in plan.files.keys)
        InkWell(
          key: ValueKey('deploy-file:$path'),
          onTap: () => state.showDeployFile(shown == path ? null : path),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                SizedBox(width: 36, child: Text(plan.edited.contains(path) ? 'EDIT' : 'ADD', style: GoogleFonts.ibmPlexMono(fontSize: 9, fontWeight: FontWeight.w500, color: plan.edited.contains(path) ? colors.mutedInk : colors.ok))),
                Expanded(child: Text(path, style: mono.copyWith(fontWeight: shown == path ? FontWeight.w500 : FontWeight.w400), overflow: TextOverflow.ellipsis)),
              ],
            ),
          ),
        ),
      if (shown != null && plan.files[shown] != null)
        Container(
          margin: const EdgeInsets.only(top: 4),
          constraints: const BoxConstraints(maxHeight: 320),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: colors.paper, border: Border.all(color: colors.border), borderRadius: BorderRadius.circular(EstateShape.control)),
          child: SingleChildScrollView(child: SelectionArea(child: Text(plan.files[shown]!, style: GoogleFonts.ibmPlexMono(fontSize: 9.5, height: 1.35, color: scheme.onSurface)))),
        ),
      if (shown != null)
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: plan.files[shown] ?? ''));
              state.showToast('Copied $shown');
            },
            icon: const Icon(Icons.copy, size: 14),
            label: const Text('Copy'),
          ),
        ),
      if (plan.flux != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(plan.flux!, style: TextStyle(fontSize: 11, color: colors.mutedInk))),
      const SizedBox(height: 10),
      FilledButton(
        onPressed: writer && state.deployDraft.submittable && !state.deployBusy ? state.openDeployPr : null,
        style: FilledButton.styleFrom(backgroundColor: scheme.onSurface, foregroundColor: scheme.surface, minimumSize: const Size(0, 36)),
        child: Text(state.deployBusy ? 'Opening…' : 'Open pull request'),
      ),
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          !writer ? 'Sign in through Cloudflare Access to open it.' : !state.deployDraft.submittable ? 'A reason and a CHG- ticket open it.' : 'Exactly these files, one commit; Flux deploys on merge.',
          style: TextStyle(fontSize: 10.5, color: writer && state.deployDraft.submittable ? colors.mutedInk : scheme.primary),
        ),
      ),
    ];
  }
}
