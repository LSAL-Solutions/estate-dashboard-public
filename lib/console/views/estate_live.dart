import 'dart:math' as math;

import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/estate_theme.dart';
import '../console_state.dart';
import '../frame/live_frame.dart';
import '../live/cluster_scene.dart';
import '../live/flow.dart';
import '../live/geometry.dart';
import '../live/live_map.dart';
import '../live/namespace_scene.dart';
import '../live/palette.dart';
import '../live/pod_live.dart';
import '../live/scene.dart';
import '../live/zoomable_board.dart';
import '../model/deploys.dart';
import '../model/estate_data.dart';
import '../overlays/editors.dart';
import '../overlays/table_view.dart';
import '../panels/estate_panel.dart';
import '../rails/estate_toolbar.dart';

/// The Estate destination: the map drilled to the cluster, a namespace or a pod in the primary
/// pane, with the kinds of traffic as filter chips over it and the nodes as terrain under it;
/// the cluster's summary (or the selected service) in the supporting pane.
class EstateLive extends StatefulWidget {
  const EstateLive({super.key, required this.supportingWidth});
  final double supportingWidth;

  /// The docked Logs editor's height in the room under the map bar: under half of it, and
  /// enough for the editor's header and a dozen lines. A room too short to keep a readable map
  /// above it (a phone, a short window) goes to the editor whole; the map returns on Close.
  static double logsHeight(double room) {
    final double h = (room * 0.45).clamp(260.0, 440.0);
    return room - h < 200 ? room : h;
  }

  @override
  State<EstateLive> createState() => _EstateLiveState();
}

class _EstateLiveState extends State<EstateLive> {
  /// The camera of whichever level is shown; the right toolbar's zoom group drives it.
  final MapCameraHub _hub = MapCameraHub();

  @override
  void dispose() {
    _hub.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final bool list = state.showAs == ShowAs.list;
    final double supportingWidth = widget.supportingWidth;
    // the Logs editor docks under the map (owner 2026-10-06: "reading logs blocks view of
    // estate"): the map gives up the editor's band and refits, and the node cards' band is the
    // editor's while it is open
    final bool logs = state.logs;
    final bool terrain = !list && !logs && state.zoom == EstateZoom.cluster && EstateData.k8sNodes.isNotEmpty;
    return LayoutBuilder(builder: (context, c) {
      // the room under the map bar, inside the pane's border
      final double room = c.maxHeight - TwoPanes.primaryDecoration.padding.vertical - 60;
      final double logsH = logs ? EstateLive.logsHeight(room) : 0;
      final bool mapRoom = !logs || logsH < room;
      // the map's room once the pane has settled: the whole width when it is closed
      final bool beside = state.paneOpen && supportingWidth > 0;
      final Size target = Size(c.maxWidth - (beside ? supportingWidth + LiveFrame.margin : 0) - (ZoomableBoard.inset(context) > 0 ? 84 : 0) - 12, c.maxHeight - 60 - (terrain ? NodeTerrain.height + 16 : 0) - logsH - 12);
      final Widget primary = Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 60, child: _MapBar()),
              // the right margin is the zoom toolbar's, which a phone does not show
              if (mapRoom) Expanded(child: list ? Padding(padding: EdgeInsets.fromLTRB(16, 0, MediaQuery.sizeOf(context).width >= 600 ? 96 : 16, 16), child: const TableView()) : _Zoomed(hub: _hub, target: target)),
              if (terrain) const Padding(padding: EdgeInsets.fromLTRB(16, 0, 16, 16), child: NodeTerrain()),
              if (logs) SizedBox(height: logsH, child: const LogsPanel()),
            ],
          ),
          // a phone pinches to zoom: the toolbar would cover a third of the map. It stays in the
          // map's room (above the node cards, or the docked editor) and shrinks to fit a short
          // window; on the map's right, clear of the navigation rail on the window's left, and
          // centred down the room (owner 2026-10-05): 12 clear of the bar above and of the cards
          // below, so its middle is the map's.
          if (MediaQuery.sizeOf(context).width >= 600 && mapRoom)
            Positioned(
              right: 16,
              top: 60 + 12,
              bottom: (terrain ? NodeTerrain.height + 16 : 0) + logsH + 12,
              child: Align(
                alignment: Alignment.centerRight,
                child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: EstateToolbar(cameraHub: list ? null : _hub)),
              ),
            ),
        ],
      );
      // a service or a cluster node (its card under the map) shows in the pane
      final Widget supporting = state.nodePane && (state.selectedNode != null || state.selectedK8sNode != null) ? const _NodePane() : const ClusterPane();
      return TwoPanes(primary: primary, supporting: supporting, supportingWidth: supportingWidth, open: state.paneOpen);
    });
  }
}

/// The drill: the cluster, a namespace or a pod, morphing between them.
class _Zoomed extends StatelessWidget {
  const _Zoomed({required this.hub, required this.target});
  final MapCameraHub hub;

  /// The room the map will have once the pane settles (open or closed): the cluster's layout
  /// is chosen for it, not for the frames of the pane's slide.
  final Size target;

  static final Map<Object, Scene> _cache = {};
  static int? _estate;

  /// One estate's scenes at a time: a new read drops the last one's.
  static Scene _cached(Estate estate, Object key, Scene Function() build) {
    if (_estate != identityHashCode(estate)) {
      _cache.clear();
      _estate = identityHashCode(estate);
    }
    return _cache[key] ??= build();
  }

  static Scene _scene(Estate estate, EstateZoom zoom, String? ns, Size target) {
    if (zoom == EstateZoom.namespace && ns != null) return _cached(estate, ('ns', ns), () => NamespaceScene.build(estate, ns));
    Scene build(double w) => _cached(estate, ('cluster', w), () => ClusterScene.build(estate, width: w));
    if (target.width <= 0 || target.height <= 0) return build(ClusterScene.widths.first);
    // Width first: the widest board the room's width takes (the pane closed: a wide board that
    // uses the width; open: the classic one), each board as tall as its namespaces need. A
    // narrower board only where it draws clearly larger (by 15%): a short, wide room. (Scoring
    // every width by its fit let the taller wide boards lose to the classic one as namespaces
    // were added, so closing the pane stopped widening the map.)
    Scene? best;
    double bestScale = 0;
    for (final double w in ClusterScene.widths.reversed) {
      final Scene s = build(w);
      final double scale = math.min(target.width / s.size.width, target.height / s.size.height);
      if (best == null) {
        if (w <= target.width || w == ClusterScene.widths.first) {
          best = s;
          bestScale = scale;
        }
      } else if (scale > bestScale * 1.15) {
        best = s;
        bestScale = scale;
      }
    }
    return best!;
  }

  static final Expando<Map<String, Scene>> _withDeploy = Expando<Map<String, Scene>>('deploys');

  /// The scene with the deploys under way drawn on it: a ribbon into each workload from where
  /// the change is coming (the CI runners while it builds and promotes, Flux while it
  /// reconciles) and a halo on the workload with the phase. The same scene when none moves.
  static Scene _deploys(Scene scene, List<DeployWatch> live) {
    final Estate estate = EstateData.current;
    final Map<String, String> on = {};
    final List<(String, String)> from = [];
    // a workload the service reports coming up (a model reading its weights) wears the halo too
    for (final n in estate.nodes) {
      if (n.statusKind == 'starting' && scene.glyph(n.id) != null) on[n.id] = 'STARTING';
    }
    for (final w in live) {
      final ServiceNode? n = w.target.node(estate);
      if (n == null || scene.glyph(n.id) == null) continue;
      on[n.id] = w.phase.label.toUpperCase();
      final String source = switch (w.phase) {
        DeployPhase.reconciling => 'well:flux-system',
        DeployPhase.rolling => '',
        _ => 'well:arc',
      };
      if (source.isNotEmpty && scene.glyph(source) != null) from.add((source, n.id));
    }
    if (on.isEmpty) return scene;
    final String key = [...on.entries.map((e) => '${e.key}=${e.value}'), ...from.map((f) => '${f.$1}>${f.$2}')].join('|');
    final Map<String, Scene> cache = _withDeploy[scene] ??= {};
    return cache[key] ??= scene.withDeploys([
      for (final (a, b) in from)
        () {
          final SceneGlyph ga = scene.glyph(a)!, gb = scene.glyph(b)!;
          final Offset d = gb.center - ga.center;
          final List<Offset> pts = d.dx.abs() >= d.dy.abs()
              ? hCurve(ga.center + Offset((d.dx >= 0 ? 1 : -1) * (ga.radius + 6), 0), gb.center - Offset((d.dx >= 0 ? 1 : -1) * (gb.radius + 10), 0))
              : vCurve(ga.center + Offset(0, (d.dy >= 0 ? 1 : -1) * (ga.radius + 6)), gb.center - Offset(0, (d.dy >= 0 ? 1 : -1) * (gb.radius + 10)));
          return SceneFlow(from: a, to: b, kind: FlowKind.deploy, points: pts, phase: 0.2);
        }(),
    ], on);
  }

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final Estate estate = EstateData.current;
    final EstateZoom zoom = state.zoom;
    final List<DeployWatch> live = state.activeDeploys;
    final Widget child = switch (zoom) {
      EstateZoom.pod when state.zoomNode != null && EstateData.nodeOrNull(state.zoomNode!) != null => PodLive(key: ValueKey('pod:${state.zoomNode}'), node: EstateData.node(state.zoomNode!), hub: hub),
      EstateZoom.namespace when state.zoomNs != null => LiveMap(
          key: ValueKey('ns:${state.zoomNs}'),
          hub: hub,
          scene: _deploys(_scene(estate, EstateZoom.namespace, state.zoomNs, target), live),
          padding: EdgeInsets.only(right: ZoomableBoard.inset(context) > 0 ? 84 : 0),
          onOpenGlyph: (g) => g.node == null ? null : (g.ghost && g.node!.namespace != null ? state.openNamespace(g.node!.namespace!) : state.openPod(g.node!.id)),
        ),
      _ => LiveMap(
          // keyed by its board, so a re-layout (the pane closing or opening) crossfades
          key: ValueKey('cluster:${_scene(estate, EstateZoom.cluster, null, target).size.width}'),
          hub: hub,
          scene: _deploys(_scene(estate, EstateZoom.cluster, null, target), live),
          padding: EdgeInsets.only(right: ZoomableBoard.inset(context) > 0 ? 84 : 0),
          onOpenField: (f) => f.ns == null ? null : state.openNamespace(f.ns!),
          onOpenGlyph: (g) {
            final ServiceNode? n = g.node;
            if (n == null) return;
            if (g.id.startsWith('well:') && n.namespace != null) {
              state.openNamespace(n.namespace!);
            } else {
              state.openPod(n.id);
            }
          },
        ),
    };
    // the drill: the new level grows out of the old one (spatial), the old one fades (effects)
    return AnimatedSwitcher(
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 420),
      switchInCurve: Easing.emphasizedDecelerate,
      switchOutCurve: Easing.emphasizedAccelerate,
      transitionBuilder: (c, a) => FadeTransition(opacity: a, child: ScaleTransition(scale: Tween(begin: 0.94, end: 1.0).animate(a), child: c)),
      child: child,
    );
  }
}

/// The bar over the map: the kinds of traffic as filter chips (each with its line), and Map / List.
class _MapBar extends StatelessWidget {
  const _MapBar();

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      child: Row(
        spacing: 8,
        children: [
          if (state.zoom != EstateZoom.cluster)
            IconButton(
              tooltip: 'Back out to the cluster',
              onPressed: () => state.zoomTo(state.zoom == EstateZoom.pod && state.zoomNs != null ? EstateZoom.namespace : EstateZoom.cluster),
              icon: const Icon(Icons.arrow_back),
            ),
          if (state.zoom != EstateZoom.cluster) _Crumbs(state: state),
          // what the map shows (traffic by kind, the services' markings, the fences, who) is the
          // toolbar's Layers menu
          const Spacer(),
          SegmentedButton<ShowAs>(
            segments: const [ButtonSegment(value: ShowAs.map, label: Text('Map')), ButtonSegment(value: ShowAs.list, label: Text('List'))],
            selected: {state.showAs},
            onSelectionChanged: (s) => state.setShowAs(s.first),
          ),
          if (!state.paneOpen)
            const PaneButton(),
        ],
      ),
    );
  }
}

class _Crumbs extends StatelessWidget {
  const _Crumbs({required this.state});
  final ConsoleState state;

  @override
  Widget build(BuildContext context) {
    final TextStyle link = GoogleFonts.archivo(fontSize: 14, fontWeight: FontWeight.w500, color: LivePalette.inkSoft);
    final TextStyle here = GoogleFonts.archivo(fontSize: 14, fontWeight: FontWeight.w600, color: LivePalette.ink);
    final ServiceNode? node = state.zoomNode == null ? null : EstateData.nodeOrNull(state.zoomNode!);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextButton(onPressed: () => state.zoomTo(EstateZoom.cluster), child: Text('Cluster', style: link)),
        const Icon(Icons.chevron_right, size: 18, color: LivePalette.muted),
        if (state.zoom == EstateZoom.pod && state.zoomNs != null) ...[
          TextButton(onPressed: () => state.openNamespace(state.zoomNs!), child: Text(state.zoomNs!, style: link)),
          const Icon(Icons.chevron_right, size: 18, color: LivePalette.muted),
          Text(node?.name ?? '', style: here),
        ] else
          Text(state.zoomNs ?? '', style: here),
      ],
    );
  }
}


/// The cluster's nodes as terrain under the map: memory and disk weather per node, the GPU arm
/// it carries, the role it plays. A card selects its node (the map dims what does not run there).
class NodeTerrain extends StatelessWidget {
  const NodeTerrain({super.key});

  /// The cards' height; with the 16 under them, the band the map gives up.
  static const double height = 138;

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final List<K8sNode> nodes = EstateData.k8sNodes;
    return SizedBox(
      height: height,
      child: LayoutBuilder(builder: (context, c) {
        // a card needs about 300 across; narrower, the cards scroll sideways
        final bool scroll = nodes.isNotEmpty && (c.maxWidth - 12 * (nodes.length - 1)) / nodes.length < 300;
        Widget card(K8sNode n) => _NodeCard(node: n, selected: state.sel == n.id, onTap: () => state.selectOnMap(n.id));
        if (scroll) {
          return ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: nodes.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, i) => SizedBox(width: 300, child: card(nodes[i])),
          );
        }
        return Row(spacing: 12, children: [for (final n in nodes) Expanded(child: card(n))]);
      }),
    );
  }
}

class _NodeCard extends StatelessWidget {
  const _NodeCard({required this.node, required this.selected, required this.onTap});
  final K8sNode node;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final double? total = node.memTotalGb, avail = node.memAvailableGb;
    final double? memUsed = total == null || avail == null ? null : total - avail;
    final double? diskUsed = node.diskTotalGb == null || node.diskFreeGb == null ? null : node.diskTotalGb! - node.diskFreeGb!;
    final bool noWorkloads = node.taints.any((t) => t.$1.contains('no-workloads'));
    final String role = [if (node.roles.contains('control-plane')) 'control plane', if (node.roles.contains('etcd')) 'etcd', if (node.roles.contains('voter-only')) 'voter only'].join(' · ');
    String tb(double gb) => gb >= 1000 ? (gb / 1000).toStringAsFixed(1) : '${gb.round()}';
    String unit(double gb) => gb >= 1000 ? 'TB' : 'GB';
    return Material(
      color: selected ? LivePalette.white : LivePalette.paper,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(EstateShape.card), side: BorderSide(color: selected ? LivePalette.ink : LivePalette.hair, width: selected ? 2 : 1)),
      child: InkWell(
        borderRadius: BorderRadius.circular(EstateShape.card),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                spacing: 8,
                children: [
                  Container(width: 10, height: 10, decoration: BoxDecoration(shape: BoxShape.circle, color: LivePalette.node(node.color))),
                  Text(node.name, style: GoogleFonts.archivo(fontSize: 16, fontWeight: FontWeight.w600, color: LivePalette.ink)),
                  // the address gives way first when the card is narrow
                  Expanded(child: node.ip == null ? const SizedBox.shrink() : Text(node.ip!, maxLines: 1, overflow: TextOverflow.ellipsis, style: GoogleFonts.ibmPlexMono(fontSize: 11, color: LivePalette.muted))),
                  if (node.arm != null)
                    _Tag(text: 'GPU · ${node.arm}', filled: true)
                  else if (noWorkloads)
                    const _Tag(text: 'No workloads', filled: false),
                  if (node.ready == false) const _Tag(text: 'NOT READY', filled: true, alert: true),
                ],
              ),
              _Bar(label: 'Memory', fraction: memUsed == null || total == null ? null : memUsed / total, words: memUsed == null ? '—' : '${memUsed.round()} of ${total!.round()} GB', warn: node.memoryPressure),
              _Bar(label: 'Disk', fraction: diskUsed == null ? null : diskUsed / node.diskTotalGb!, words: diskUsed == null ? '—' : '${tb(diskUsed)} of ${tb(node.diskTotalGb!)} ${unit(node.diskTotalGb!)}', warn: node.diskPressure),
              Text(
                [if (role.isNotEmpty) role, if (node.pods != null) '${node.pods} pods', if (node.cpuFrac != null) 'CPU ${(node.cpuFrac! * 100).round()}%'].join(' · '),
                style: GoogleFonts.archivo(fontSize: 12, color: LivePalette.muted),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.text, required this.filled, this.alert = false});
  final String text;
  final bool filled;
  final bool alert;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 24,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: alert ? LivePalette.emberContainer : filled ? LivePalette.quiet : null,
        borderRadius: BorderRadius.circular(EstateShape.tag),
        border: filled ? null : Border.all(color: LivePalette.border),
      ),
      child: Text(text, style: GoogleFonts.archivo(fontSize: 12, fontWeight: FontWeight.w600, color: alert ? LivePalette.emberDeep : LivePalette.ink)),
    );
  }
}

/// An M3 linear progress indicator (Expressive: a gap before the track and a stop dot).
class _Bar extends StatelessWidget {
  const _Bar({required this.label, required this.fraction, required this.words, this.warn = false});
  final String label;
  final double? fraction;
  final String words;
  final bool warn;

  @override
  Widget build(BuildContext context) {
    final double f = (fraction ?? 0).clamp(0.0, 1.0);
    final Color active = warn || f >= 0.9 ? LivePalette.ember : f >= 0.8 ? LivePalette.brass : LivePalette.ink;
    return Row(
      spacing: 10,
      children: [
        SizedBox(width: 52, child: Text(label, style: GoogleFonts.archivo(fontSize: 12, color: LivePalette.muted))),
        Expanded(
          child: LayoutBuilder(builder: (context, c) {
            final double w = c.maxWidth;
            final double a = fraction == null ? 0 : (w - 8) * f;
            return SizedBox(
              height: 8,
              child: Stack(
                children: [
                  if (a > 0) Positioned(left: 0, top: 2, width: a, height: 4, child: DecoratedBox(decoration: BoxDecoration(color: active, borderRadius: BorderRadius.circular(EstateShape.bar)))),
                  Positioned(left: a > 0 ? a + 4 : 0, right: 0, top: 2, height: 4, child: DecoratedBox(decoration: BoxDecoration(color: LivePalette.hair, borderRadius: BorderRadius.circular(EstateShape.bar)))),
                  Positioned(right: 0, top: 2, width: 4, height: 4, child: DecoratedBox(decoration: BoxDecoration(color: active, shape: BoxShape.circle))),
                ],
              ),
            );
          }),
        ),
        SizedBox(width: 94, child: Text(words, textAlign: TextAlign.right, style: GoogleFonts.ibmPlexMono(fontSize: 11, color: LivePalette.ink))),
      ],
    );
  }
}

// ---- the supporting pane ----

/// The selected service, as the existing detail panel, under a header that closes back to the
/// cluster's summary.
class _NodePane extends StatelessWidget {
  const _NodePane();

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
          child: Row(
            children: [
              IconButton(tooltip: 'Back to the cluster', onPressed: state.closeNodePane, icon: const Icon(Icons.arrow_back)),
              const Spacer(),
              // the analyst grows out of this button and reads the node by itself (never a visitor's)
              if (state.selectedNode != null && !state.visitor)
                Builder(
                  builder: (context) => TextButton.icon(
                    onPressed: () {
                      final RenderBox box = context.findRenderObject()! as RenderBox;
                      state.openAnalyst(state.sel, from: box.localToGlobal(Offset.zero) & box.size);
                    },
                    icon: const Icon(Icons.auto_awesome, size: 18),
                    label: const Text('Look into it'),
                  ),
                ),
              if (state.zoom != EstateZoom.pod && state.selectedNode?.workload != null)
                TextButton.icon(onPressed: () => state.openPod(state.sel), icon: const Icon(Icons.zoom_in), label: const Text('Open the pod')),
              IconButton(tooltip: 'Close the pane (the map takes the width)', onPressed: state.togglePane, icon: const Icon(Icons.keyboard_double_arrow_right)),
            ],
          ),
        ),
        const Expanded(child: Padding(padding: EdgeInsets.fromLTRB(16, 0, 16, 12), child: EstatePanel())),
      ],
    );
  }
}

/// The cluster's own summary: a headline, then Now · Changes · Events.
class ClusterPane extends StatefulWidget {
  const ClusterPane({super.key});

  @override
  State<ClusterPane> createState() => _ClusterPaneState();
}

class _ClusterPaneState extends State<ClusterPane> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final Estate estate = EstateData.current;
    final List<ServiceNode> watch = [for (final n in estate.nodes) if (n.reading.satKnown && n.reading.sat >= 0.7 && n.reading.headline?.$1 == 'mem') n];
    final int services = estate.nodes.where((n) => n.group != 'edge').length;
    final String headline = state.alertCount > 0
        ? '${state.alertCount == 1 ? 'One alert' : '${state.alertCount} alerts'}.'
        : watch.isEmpty
            ? 'Calm. Nothing needs you.'
            : 'Calm. ${watch.length == 1 ? 'One thing' : '${watch.length} things'} to watch.';
    final String body = state.alertCount > 0
        ? state.summary
        : watch.isEmpty
            ? 'Every service sits inside its objectives.'
            : '${watch.map((n) => '${n.name} holds ${(n.reading.sat * 100).round()}% of its memory limit').join('; ')}. Everything else sits well inside its objectives.';
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 22, 24, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(estate.isFixture ? 'THE BOARD\'S ESTATE · FIXTURES' : ['CLUSTER', '$services SERVICES', if (EstateData.k8sNodes.isNotEmpty) '${EstateData.k8sNodes.length} NODES'].join(' · '), style: GoogleFonts.ibmPlexMono(fontSize: 11, letterSpacing: 0.9, color: LivePalette.muted))),
              IconButton(tooltip: 'Close the pane (the map takes the width)', visualDensity: VisualDensity.compact, onPressed: state.togglePane, icon: const Icon(Icons.keyboard_double_arrow_right, size: 20)),
            ],
          ),
          const SizedBox(height: 4),
          Text(headline, style: GoogleFonts.newsreader(fontSize: 32, height: 1.18, fontWeight: FontWeight.w500, letterSpacing: -0.3, color: state.alertCount > 0 ? LivePalette.emberDeep : LivePalette.ink)),
          const SizedBox(height: 10),
          Text(body, style: GoogleFonts.archivo(fontSize: 14, height: 1.42, color: LivePalette.inkSoft)),
          const SizedBox(height: 14),
          _Tabs(index: _tab, labels: const ['Now', 'Changes', 'Events'], onTap: (i) => setState(() => _tab = i)),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(top: 12),
              child: switch (_tab) {
                1 => const _ChangesTab(),
                2 => const _EventsTab(),
                _ => const _NowTab(),
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _Tabs extends StatelessWidget {
  const _Tabs({required this.index, required this.labels, required this.onTap});
  final int index;
  final List<String> labels;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFDDD8CF)))),
      child: Row(
        children: [
          for (final (i, l) in labels.indexed)
            Expanded(
              child: Semantics(
                selected: i == index,
                button: true,
                child: InkWell(
                  onTap: () => onTap(i),
                  child: SizedBox(
                    height: 48,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Text(l, style: GoogleFonts.archivo(fontSize: 14, fontWeight: i == index ? FontWeight.w600 : FontWeight.w500, color: i == index ? LivePalette.ink : LivePalette.muted)),
                        if (i == index) Positioned(bottom: 0, child: Container(width: 48, height: 3, decoration: const BoxDecoration(color: LivePalette.ink, borderRadius: BorderRadius.vertical(top: Radius.circular(EstateShape.bar))))),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.leading, required this.title, this.sub, this.trailing, this.onTap});
  final Widget leading;
  final String title;
  final String? sub;
  final String? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFE6E1D8)))),
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          spacing: 14,
          children: [
            SizedBox(width: 28, child: Center(child: leading)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title, style: GoogleFonts.archivo(fontSize: 14, fontWeight: FontWeight.w600, color: LivePalette.ink)),
                  if (sub != null) Text(sub!, style: GoogleFonts.archivo(fontSize: 12, color: LivePalette.muted), maxLines: 2, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
            if (trailing != null) Text(trailing!, style: GoogleFonts.ibmPlexMono(fontSize: 13, color: LivePalette.ink)),
          ],
        ),
      ),
    );
  }
}

String _count(num v) {
  if (v >= 1e6) return '${(v / 1e6).toStringAsFixed(2)} M';
  if (v >= 1e4) return '${(v / 1e3).toStringAsFixed(1)} k';
  final String s = v.round().toString();
  return s.length > 3 ? '${s.substring(0, s.length - 3)},${s.substring(s.length - 3)}' : s;
}

class _NowTab extends StatelessWidget {
  const _NowTab();

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final Estate estate = EstateData.current;
    final Map<String, num> c = estate.counters;
    final ServiceNode? nats = EstateData.nodeOrNull('nats');
    final LakeWorkspace? lake = estate.lake;
    final num stored = lake?.buckets.fold<num>(0, (a, b) => a + (b.bytes ?? 0)) ?? 0;
    final int objects = lake?.buckets.fold<int>(0, (a, b) => a + (b.objects ?? 0)) ?? 0;
    String? ttft(String id) {
      final int? ms = EstateData.models.where((m) => m.id == id).firstOrNull?.ttft;
      if (ms == null || ms <= 0) return null;
      return ms >= 1000 ? '${(ms / 1000).toStringAsFixed(1)} s' : '$ms ms';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('TRAFFIC, BY KIND', style: GoogleFonts.ibmPlexMono(fontSize: 11, letterSpacing: 0.9, color: LivePalette.muted)),
        if (c.containsKey('cf_total')) _Row(leading: CustomPaint(size: const Size(28, 10), painter: FlowSwatch(FlowKind.request)), title: 'Requests', sub: 'through the tunnels · ${c['cf_5xx'] ?? 0} errors', trailing: _count(c['cf_total']!)),
        if (c.containsKey('omni_success')) _Row(leading: CustomPaint(size: const Size(28, 10), painter: FlowSwatch(FlowKind.inference)), title: 'Inference · omni', sub: 'completions${ttft('omni') == null ? '' : ' · first token p99 ${ttft('omni')}'}', trailing: _count(c['omni_success']!)),
        if (c.containsKey('lightning_success')) _Row(leading: CustomPaint(size: const Size(28, 10), painter: FlowSwatch(FlowKind.inference)), title: 'Inference · lightning', sub: 'completions${ttft('lightning') == null ? '' : ' · first token p99 ${ttft('lightning')}'}', trailing: _count(c['lightning_success']!)),
        if (c.containsKey('nats_in')) _Row(leading: CustomPaint(size: const Size(28, 10), painter: FlowSwatch(FlowKind.message)), title: 'Messages into NATS', sub: nats?.reading.headline == null ? 'held for the subscribers' : '${nats!.reading.headline!.$2} a second · held for the subscribers', trailing: _count(c['nats_in']!)),
        if (lake != null && !lake.failed) _Row(leading: CustomPaint(size: const Size(28, 10), painter: FlowSwatch(FlowKind.storage)), title: 'Settled in the lake', sub: '$objects objects', trailing: bytesWords(stored)),
        if (c.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Counts since each service last started.', style: GoogleFonts.archivo(fontSize: 12, color: LivePalette.muted))),
        if (!state.visitor) ..._ask(state),
      ],
    );
  }

  /// Ask the estate: the owner's, never a visitor's.
  static List<Widget> _ask(ConsoleState state) => [
        const SizedBox(height: 20),
        Text('ASK THE ESTATE', style: GoogleFonts.ibmPlexMono(fontSize: 11, letterSpacing: 0.9, color: LivePalette.muted)),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final q in const ['What changed today?', 'What needs me?', 'Is live ready for Sunday?'])
              ActionChip(
                avatar: const Icon(Icons.auto_awesome, size: 16, color: LivePalette.sea),
                label: Text(q),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(EstateShape.control)),
                side: const BorderSide(color: LivePalette.outline),
                onPressed: state.openComposer,
              ),
          ],
        ),
      ];
}

class _ChangesTab extends StatelessWidget {
  const _ChangesTab();

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final List<CiRun> ci = EstateData.ci;
    final List<Kustomization> ks = EstateData.kustomizations;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('CI', style: GoogleFonts.ibmPlexMono(fontSize: 11, letterSpacing: 0.9, color: LivePalette.muted)),
        if (ci.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Text('No CI runs read.', style: GoogleFonts.archivo(fontSize: 13, color: LivePalette.muted))),
        for (final r in ci.take(6))
          _Row(
            leading: Icon(r.conclusion == 'success' ? Icons.check_circle_outline : r.conclusion == null ? Icons.timelapse : Icons.error_outline, color: r.conclusion == 'failure' ? LivePalette.ember : LivePalette.ink),
            title: '${r.name} · ${r.branch ?? ''} · ${r.event == 'pull_request' ? 'pull request' : r.event ?? ''}',
            sub: '${r.repo.split('/').last}${r.sha == null ? '' : ' · ${r.sha!.substring(0, r.sha!.length < 7 ? r.sha!.length : 7)}'}',
            trailing: r.at == null ? null : '${clockWords(r.at)}Z',
            onTap: r.url == null ? null : () => state.openUrl(r.url, what: 'the run'),
          ),
        const SizedBox(height: 18),
        Text('FLUX', style: GoogleFonts.ibmPlexMono(fontSize: 11, letterSpacing: 0.9, color: LivePalette.muted)),
        if (ks.isNotEmpty)
          _Row(
            leading: Icon(Icons.sync, color: ks.every((k) => k.ready) ? LivePalette.ink : LivePalette.brass),
            title: '${ks.where((k) => k.ready).length} of ${ks.length} Kustomizations Ready',
            sub: ks.map((k) => k.name).join(', '),
          ),
        if (!state.visitor) ...[
          const SizedBox(height: 12),
          Align(alignment: Alignment.centerLeft, child: OutlinedButton(onPressed: () => state.pickView(ConsoleView.delivery), child: const Text('Open Delivery'))),
        ],
      ],
    );
  }
}

class _EventsTab extends StatelessWidget {
  const _EventsTab();

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final List<BriefRow> rows = [...EstateData.needsYou, ...EstateData.overnight];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('SINCE YOU LEFT', style: GoogleFonts.ibmPlexMono(fontSize: 11, letterSpacing: 0.9, color: LivePalette.muted)),
        if (rows.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Text('Nothing happened that needs you.', style: GoogleFonts.archivo(fontSize: 13, color: LivePalette.muted))),
        for (final r in rows.take(8))
          _Row(
            leading: Icon(r.title.toLowerCase().contains('fail') || r.title.toLowerCase().contains('unhealthy') ? Icons.warning_amber_rounded : Icons.info_outline, color: r.title.toLowerCase().contains('fail') || r.title.toLowerCase().contains('unhealthy') ? LivePalette.brass : LivePalette.muted),
            title: r.title,
            sub: r.sub,
          ),
        if (!state.visitor) ...[
          const SizedBox(height: 14),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.tonalIcon(
              style: FilledButton.styleFrom(backgroundColor: LivePalette.seaContainer, foregroundColor: LivePalette.onSeaContainer),
              onPressed: state.openComposer,
              icon: const Icon(Icons.auto_awesome),
              label: const Text('Ask about these'),
            ),
          ),
        ],
      ],
    );
  }
}
