import 'package:estate_dashboard/console/model/estate_data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

/// The traps every console test shares.
///
/// - The console ticks every 90 ms while playing, so `pumpAndSettle` never settles: [settle]
///   pumps a fixed number of frames instead.
/// - The test font draws every glyph as a 1 em square; scaled to 0.62 it takes the width a real
///   mono/sans face takes, so layout is realistic.
/// - The bundled fonts load inside `runAsync` before the frames that are measured, so no font
///   registers between a layout and its paint.
/// - `EstateData.current` goes back to the fixtures on teardown, and every test unmounts the
///   app at its end so the console's clock is cancelled.

/// No network for fonts: the bundled assets or the test font.
void noRuntimeFonts() => GoogleFonts.config.allowRuntimeFetching = false;

/// Pump a few frames (the 90 ms clock keeps the tree busy).
Future<void> settle(WidgetTester tester, {int frames = 4}) async {
  for (int i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The 1440×900 stage at DPR 1, the text scale trap, the fonts preloaded, the fixtures restored.
Future<void> pumpConsole(WidgetTester tester, Widget app) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = 0.62;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(() => EstateData.current = Estate.fixtures);
  await tester.runAsync(() async {
    await tester.pumpWidget(app);
    await GoogleFonts.pendingFonts();
  });
  await settle(tester);
}

/// Unmount so the console's clock is cancelled.
Future<void> unmount(WidgetTester tester) => tester.pumpWidget(const SizedBox());

/// A live estate the way the ops service sends it: the new `map`/`edges`/`alerts`/`delivery`
/// shapes with one old-shape edge pair, readings the service did not measure as null, a node
/// with a workload and a runbook, and a status that is bad without being on the alert list.
///
/// The 2026-10-02 additions, every one optional on the client: `k8s.nodeOrder` and
/// `k8s.nodes[name]` (roles, taints, conditions, memory, disk, pods, arm, local path, colour,
/// net, ready, ip, version); `nodes[].kind`, `pods: [{name, node, ready, restarts}]`, `tier`
/// and `reading.headline: {label, value} | null` (the edge sends none of these, so it keeps
/// the four station readings); `map.grid` and `map.tiers`; `boundaries[]` with `kind: "tier"`;
/// a `tunnel:<name>` edge-box node; a `settle` edge; an alert whose node is `node:spark3`.
Map<String, dynamic> liveEstateJson() => {
      'object': 'QuantlayEstateV1',
      'at': '2026-10-02T09:15:00+00:00',
      'map': {
        'board': [1200, 900],
        'pitch': [120, 108],
        'legend': 'READINGS: THROUGHPUT ↖  P99 ↗  ERRORS ↘  SATURATION ↙ · MEASURED EACH TICK · — = NOT MEASURED',
        'nodes': 6,
        'namespaces': ['quantlay', 'kube-system'],
        'hosts': <String>[],
        'grid': {'cols': 4, 'cellW': 120, 'cellH': 108, 'gutter': 20},
        'tiers': ['edge', 'app', 'platform', 'control'],
      },
      'k8s': {
        'nodeOrder': ['spark1', 'spark2', 'spark3'],
        'nodes': {
          'spark1': {
            'ready': true, 'ip': '10.10.12.1', 'version': 'v1.33.4+k3s1', 'net': {'policy': 'ok'}, 'roles': ['control-plane', 'etcd'], 'taints': <Object>[],
            'conditions': {'memoryPressure': false, 'diskPressure': false, 'pidPressure': false},
            'cpuAllocatable': 20, 'memTotalGb': 121.0, 'memAvailableGb': 36.0, 'memRequestsGb': 12.0, 'diskFreeGb': 1800.0, 'diskTotalGb': 3600.0, 'pods': 14, 'arm': 'omni', 'localPathGb': 42.0, 'color': 0,
          },
          'spark2': {
            'ready': true, 'ip': '10.10.12.2', 'version': 'v1.33.4+k3s1', 'net': {'policy': 'ok'}, 'roles': ['control-plane', 'etcd', 'voter-only'], 'taints': [{'key': 'quantlay.world/no-workloads', 'effect': 'NoSchedule'}],
            'conditions': {'memoryPressure': false, 'diskPressure': false, 'pidPressure': false},
            'cpuAllocatable': 20, 'memTotalGb': 121.0, 'memAvailableGb': 98.0, 'memRequestsGb': 1.0, 'diskFreeGb': 900.0, 'diskTotalGb': 3600.0, 'pods': 4, 'arm': null, 'localPathGb': 0.0, 'color': 1,
          },
          'spark3': {
            'ready': true, 'ip': '10.10.13.2', 'version': 'v1.33.4+k3s1', 'net': {'policy': 'degraded'}, 'roles': ['control-plane', 'etcd'], 'taints': <Object>[],
            'conditions': {'memoryPressure': true, 'diskPressure': false, 'pidPressure': false},
            'cpuAllocatable': 20, 'memTotalGb': 121.0, 'memAvailableGb': 31.0, 'memRequestsGb': 40.0, 'diskFreeGb': null, 'diskTotalGb': null, 'pods': 16, 'arm': 'lightning', 'localPathGb': 258.0, 'color': 2,
          },
        },
      },
      'nodes': [
        {
          'id': 'edge', 'name': 'quantlay.world', 'type': 'DNS', 'group': 'edge', 'vendor': 'Cloudflare', 'x': 70, 'y': 120, 'env': 'prod', 'owner': 'platform', 'path': 'EDGE › ZONE · QUANTLAY.WORLD', 'cost': 0.0,
          'reading': {'thr': 12.5, 'p99': null, 'err': 0.1, 'sat': null, 'breakerOpen': false}, 'fleet': {'size': 1, 'what': 'zone', 'bad': 0}, 'instances': null, 'status': 'OK', 'detail': 'tunnel connections [4, 4]', 'slo': null, 'workload': null,
        },
        {
          'id': 'tunnel:quantlay', 'name': 'quantlay tunnel', 'type': 'LOAD BALANCER', 'group': 'edge', 'vendor': 'Cloudflare Tunnel', 'x': 70, 'y': 300, 'env': 'prod', 'owner': 'platform', 'path': 'EDGE › TUNNEL · QUANTLAY', 'cost': 0.0, 'tier': 'edge',
          'reading': {'thr': null, 'p99': null, 'err': null, 'sat': null, 'headline': null}, 'fleet': {'size': 1, 'what': 'tunnel', 'bad': 0}, 'instances': null, 'status': 'OK', 'detail': 'quantlay.world · lab.quantlay.world', 'slo': null, 'workload': null,
        },
        {
          'id': 'cf', 'name': 'cloudflared', 'type': 'LOAD BALANCER', 'group': 'ns:quantlay', 'vendor': 'Cloudflare Tunnel', 'x': 300, 'y': 180, 'env': 'prod', 'owner': 'platform', 'path': 'K3S › NS · QUANTLAY › CELL', 'cost': 0.0,
          'reading': {'thr': 12.5, 'p99': null, 'err': 0.1, 'sat': null, 'headline': {'label': 'conns', 'value': '7/8'}}, 'fleet': {'size': 2, 'what': 'tunnel connectors', 'bad': 1}, 'instances': null, 'status': 'DEGRADED', 'detail': 'one cell at 3 connections', 'slo': null,
          'kind': 'Deployment', 'tier': 'app',
          'pods': [
            {'name': 'cloudflared-6b7c8d9e-a1b2c', 'node': 'spark1', 'ready': true, 'restarts': 0},
            {'name': 'cloudflared-6b7c8d9e-d3e4f', 'node': 'spark3', 'ready': true, 'restarts': 1},
          ],
        },
        {
          'id': 'web', 'name': 'quantlay-web', 'type': 'CONTAINERS', 'group': 'ns:quantlay', 'vendor': 'nginx · web cell', 'x': 420, 'y': 180, 'env': 'prod', 'owner': 'product', 'path': 'K3S › NS · QUANTLAY › DEPLOY · QUANTLAY-WEB', 'cost': 0.0,
          'reading': {'thr': 12.5, 'p99': null, 'err': 0.0, 'sat': 0.31, 'headline': {'label': 'sat', 'value': '31%'}}, 'fleet': {'size': 2, 'what': 'web cells', 'bad': 0}, 'instances': 2, 'status': 'OK', 'detail': 'web@c675c2d8',
          'slo': {'objective': '99% of requests succeed over 30 days', 'budgetLeft': 0.9, 'burn': 0.3},
          'workload': {'kind': 'deployment', 'namespace': 'quantlay', 'name': 'quantlay-web', 'container': 'nginx'},
          'runbook': [
            {'step': 'Check the rollout and the cells', 'kind': 'READ'},
            {'step': 'Restart one cell at a time', 'kind': 'ACTION', 'action': 'restart'},
          ],
          'kind': 'Deployment', 'tier': 'app',
          'pods': [
            {'name': 'quantlay-web-7d9f8b6c4-x2k9z', 'node': 'spark3', 'ready': false, 'restarts': 3},
            {'name': 'quantlay-web-7d9f8b6c4-q7m2p', 'node': 'spark1', 'ready': true, 'restarts': 0},
          ],
        },
        {
          'id': 'dns', 'name': 'coredns', 'type': 'DNS', 'group': 'ns:kube-system', 'vendor': 'CoreDNS', 'x': 300, 'y': 620, 'env': 'shared', 'owner': 'platform', 'path': 'K3S › NS · KUBE-SYSTEM', 'cost': 0.0,
          'reading': {'thr': 0.0, 'p99': null, 'err': 0.0, 'sat': 0.1, 'headline': null}, 'fleet': {'size': 3, 'what': 'resolvers', 'bad': 0}, 'status': 'OK', 'detail': '', 'slo': null,
          'kind': 'Deployment', 'tier': 'platform',
          'pods': [
            {'name': 'coredns-5f6a7b8c9-aaaaa', 'node': 'spark1', 'ready': true, 'restarts': 0},
            {'name': 'coredns-5f6a7b8c9-bbbbb', 'node': 'spark2', 'ready': true, 'restarts': 0},
            {'name': 'coredns-5f6a7b8c9-ccccc', 'node': 'spark3', 'ready': true, 'restarts': 0},
          ],
        },
        {
          'id': 'etcd', 'name': 'etcd', 'type': 'DATABASE', 'group': 'ns:kube-system', 'vendor': 'k3s', 'x': 420, 'y': 620, 'env': 'shared', 'owner': 'platform', 'path': 'K3S › SERVERS', 'cost': 0.0, 'tier': 'control',
          'reading': {'thr': null, 'p99': null, 'err': null, 'sat': null, 'headline': null}, 'fleet': {'size': 3, 'what': 'members', 'bad': 0}, 'status': 'OK', 'detail': 'db 48 MB', 'slo': null,
        },
      ],
      'edges': [
        {'from': 'edge', 'to': 'cf', 'kind': 'traffic'},
        {'from': 'cf', 'to': 'web', 'kind': 'traffic'},
        {'from': 'dns', 'to': 'web', 'kind': 'lookup'},
        ['etcd', 'web'],
        {'from': 'tunnel:quantlay', 'to': 'cf', 'kind': 'traffic'},
        {'from': 'web', 'to': 'etcd', 'kind': 'settle'},
      ],
      'boundaries': [
        {'kind': 'account', 'label': 'EDGE · CLOUDFLARE', 'x': 20, 'y': 60, 'w': 100, 'h': 120},
        {'kind': 'account', 'label': 'K3S · CLUSTER', 'x': 140, 'y': 40, 'w': 1040, 'h': 840},
        {'kind': 'tier', 'label': 'APPS', 'x': 150, 'y': 50, 'w': 1020, 'h': 420},
        {'kind': 'tier', 'label': 'PLATFORM', 'x': 150, 'y': 470, 'w': 1020, 'h': 200},
        {'kind': 'tier', 'label': 'CONTROL PLANE', 'x': 150, 'y': 670, 'w': 1020, 'h': 200},
        {'kind': 'namespace', 'label': 'NS · QUANTLAY', 'x': 160, 'y': 60, 'w': 500, 'h': 400},
        {'kind': 'namespace', 'label': 'NS · KUBE-SYSTEM', 'x': 160, 'y': 480, 'w': 500, 'h': 380},
      ],
      'alerts': [
        {'node': 'web', 'chip': 'MEMORY 36 GB FREE · SPARK1', 'sentence': 'spark1 has 36 GB available (below the 40 GB launch gate)'},
        {'node': 'web', 'chip': 'NET POLICY DEGRADED · SPARK3', 'sentence': 'spark3 is out of network policy fabric (degraded)'},
        {'node': 'etcd', 'chip': '1 SCRAPE TARGET DOWN', 'sentence': 'Prometheus cannot reach 1 of 9 targets'},
        {'node': 'node:spark3', 'chip': 'MEMORY PRESSURE · SPARK3', 'sentence': 'spark3 reports memory pressure'},
      ],
      'changes': [
        {'pr': 7, 'title': 'quantlay/quantlay-web deployment · web@c675c2d8', 'status': 'live', 'by': 'pipeline'},
      ],
      'sinceYouLeft': {'needsYou': <Object>[], 'overnight': <Object>[], 'changedByWho': <Object>[], 'different': <Object>[], 'comingToday': <Object>[]},
      'platformServices': [
        {
          'id': 'quantlay/quantlay-web', 'team': 'quantlay', 'template': 'quantlay-infra', 'behind': 0, 'drift': <String>[], 'lead': 0, 'deploysPerWeek': 0, 'changeFail': 0, 'costPerDay': 0, 'exceptions': <String>[], 'escape': null,
          'checks': [['Managed in quantlay-infra', true], ['Image pinned by digest', true]], 'ready': 2, 'wanted': 2, 'restarts': 0, 'memoryGb': 1.0, 'revisions': 3, 'pinned': true, 'onRoad': true, 'kind': 'deployment', 'image': 'registry.local/quantlay-web@sha256:c675c2d8',
        },
      ],
      'teams': [
        {'name': 'quantlay', 'road': 1, 'of': 1, 'byHand': 0},
      ],
      'policies': <Object>[],
      'delivery': {
        'days': [
          {'at': 1, 'merged': 2, 'failed': 0},
        ],
        'prs': [
          {
            'repo': 'quantlay/quantlay-infra', 'number': 12, 'title': 'Scale the lab cell', 'author': 'estate-console[bot]', 'head': 'console/scale-quantlay-web-chg-7', 'base': 'main', 'draft': false, 'state': 'open',
            'updatedAt': '2026-10-02T09:10:00Z', 'mergedAt': null, 'url': 'https://github.com/quantlay/quantlay-infra/pull/12', 'byConsole': true, 'askId': 'ask_1', 'applied': null,
            'stages': [
              {'name': 'PR', 'fill': 0.5, 'label': 'open'},
              {'name': 'LAB', 'fill': 1.0, 'label': 'applied'},
              {'name': 'PROD', 'fill': 0.0, 'label': 'waiting'},
            ],
          },
        ],
        'kustomizations': [
          {'name': 'quantlay-prod', 'namespace': 'flux-system', 'ready': false, 'suspended': false, 'revision': 'main@sha1:0b4c2e1f9a7d3c5b', 'attempted': 'main@sha1:0b4c2e1f9a7d3c5b', 'message': 'reconciliation in progress', 'path': './k8s/prod'},
        ],
        'ci': [
          {'repo': 'quantlay/quantlay-infra', 'name': 'build', 'branch': 'development', 'event': 'push', 'status': 'completed', 'conclusion': 'success', 'url': 'https://github.com/quantlay/quantlay-infra/actions/runs/1', 'at': '2026-10-02T09:00:00Z', 'sha': 'abc1234def56'},
        ],
        'readAt': '2026-10-02T09:15:00+00:00',
        'error': null,
      },
      'models': [
        {'id': 'omni', 'kind': 'SELF-HOSTED', 'rt': 'vLLM · spark1', 'ver': 'http://10.10.12.1:8600', 'status': 'OK', 'rps': 2, 'ttft': 300, 'err': 0.0, 'sat': 0.4, 'cost': 0},
      ],
      'agents': [
        {'id': 'watcher', 'kind': 'OPERATOR', 'owner': 'platform', 'model': 'no model · rules', 'mi': 'quantlay-ops', 'rph': 360, 'steps': 9, 'fail': 0, 'tok': 0, 'bud': 0, 'status': 'RUNNING', 'scopes': ['k8s:read'], 'runs': ['c', 'c', 'c', 'c', 'c', 'c'], 'runSteps': <Object>[], 'note': 'reads only'},
      ],
      'asks': <Object>[],
      'sources': [
        {'name': 'k3s API (in-cluster)', 'scope': 'nodes, pods, workloads', 'mode': 'READ', 'sync': 'every tick', 'connected': true},
        {'name': 'GitHub · quantlay-infra', 'scope': 'code, pull requests', 'mode': 'WRITES VIA PR', 'sync': 'not wired', 'connected': false},
      ],
    };

/// `GET /k8s/workload` for the web cell: two pods worst first (one crash-looping), two
/// revisions, one Warning event, a pinned image, a Service with one endpoint not ready.
Map<String, dynamic> workloadJson() => {
      'at': 1759395900.0,
      'snapshotAt': 1759395890.0,
      'workload': {
        'kind': 'deployment', 'namespace': 'quantlay', 'name': 'quantlay-web', 'generation': 12, 'observedGeneration': 12,
        'replicas': {'wanted': 2, 'ready': 1, 'updated': 2, 'available': 1},
        'strategy': {'type': 'RollingUpdate', 'maxSurge': '25%', 'maxUnavailable': '25%'},
        'selector': {'app': 'quantlay-web'}, 'release': 'web@c675c2d8', 'managed': true, 'manifest': 'k8s/quantlay/web.yaml', 'revision': 12,
        'images': [{'container': 'nginx', 'image': 'registry.local/quantlay-web@sha256:c675c2d8aa', 'digest': 'sha256:c675c2d8aa', 'pinned': true}],
        'conditions': [{'type': 'Available', 'status': 'False', 'reason': 'MinimumReplicasUnavailable', 'since': '2026-10-02T09:14:00Z'}],
        'node': 'spark1',
      },
      'revisions': [
        {'revision': 12, 'replicaSet': 'quantlay-web-7d9f8b6c4', 'images': ['registry.local/quantlay-web@sha256:c675c2d8aa'], 'release': 'web@c675c2d8', 'replicas': 2, 'created': '2026-10-01T12:55:00Z', 'current': true},
        {'revision': 11, 'replicaSet': 'quantlay-web-5c8d7e6f5', 'images': ['registry.local/quantlay-web@sha256:813c4046bb'], 'release': 'web@813c4046', 'replicas': 0, 'created': '2026-09-29T08:53:00Z', 'current': false},
      ],
      'pods': [
        {
          'name': 'quantlay-web-7d9f8b6c4-x2k9z', 'node': 'spark3', 'ip': '10.42.0.9', 'hostIP': '10.10.12.3', 'phase': 'Running', 'ready': false, 'qos': 'Burstable', 'startTime': '2026-10-02T09:12:00Z', 'ageSeconds': 180, 'restarts': 3,
          'lastReason': 'CrashLoopBackOff', 'lastReasonAt': '2026-10-02T09:14:50Z', 'deleting': false, 'conditions': {'Ready': 'False', 'ContainersReady': 'False'},
          'containers': [
            {'name': 'nginx', 'image': 'registry.local/quantlay-web@sha256:c675c2d8aa', 'imageID': 'sha256:c675c2d8aa', 'ready': false, 'restarts': 3, 'state': {'kind': 'waiting', 'reason': 'CrashLoopBackOff', 'message': 'back-off 40s', 'exitCode': null, 'since': null}, 'lastState': {'kind': 'terminated', 'reason': 'Error', 'message': '', 'exitCode': 1, 'since': '2026-10-02T09:14:40Z'},
             'requests': {'cpuMillis': 100, 'memBytes': 134217728}, 'limits': {'cpuMillis': 500, 'memBytes': 536870912}, 'usage': {'cpuMillis': null, 'memBytes': null}},
          ],
          'initContainers': <Object>[],
        },
        {
          'name': 'quantlay-web-7d9f8b6c4-q7m2p', 'node': 'spark1', 'ip': '10.42.1.4', 'hostIP': '10.10.12.1', 'phase': 'Running', 'ready': true, 'qos': 'Burstable', 'startTime': '2026-10-01T06:15:00Z', 'ageSeconds': 97200, 'restarts': 0,
          'lastReason': null, 'lastReasonAt': null, 'deleting': false, 'conditions': {'Ready': 'True', 'ContainersReady': 'True'},
          'containers': [
            {'name': 'nginx', 'image': 'registry.local/quantlay-web@sha256:c675c2d8aa', 'imageID': 'sha256:c675c2d8aa', 'ready': true, 'restarts': 0, 'state': {'kind': 'running', 'reason': null, 'message': null, 'exitCode': null, 'since': '2026-10-01T06:15:10Z'}, 'lastState': null,
             'requests': {'cpuMillis': 100, 'memBytes': 134217728}, 'limits': {'cpuMillis': 500, 'memBytes': 536870912}, 'usage': {'cpuMillis': 12, 'memBytes': 48000000}},
          ],
          'initContainers': [
            {'name': 'init-config', 'image': 'busybox:1.36', 'imageID': 'sha256:aa', 'ready': true, 'restarts': 0, 'state': {'kind': 'terminated', 'reason': 'Completed', 'message': null, 'exitCode': 0, 'since': '2026-10-01T06:15:05Z'}, 'lastState': null, 'requests': {'cpuMillis': null, 'memBytes': null}, 'limits': {'cpuMillis': null, 'memBytes': null}, 'usage': {'cpuMillis': null, 'memBytes': null}},
          ],
        },
      ],
      'endpoints': [
        {'service': 'quantlay-web', 'ready': ['10.42.1.4'], 'notReady': ['10.42.0.9']},
      ],
      'pvcs': <Object>[],
      'events': [eventJson(), {'at': '2026-10-02T09:12:01Z', 'type': 'Normal', 'reason': 'Scheduled', 'object': 'Pod/quantlay-web-7d9f8b6c4-x2k9z', 'message': 'Successfully assigned quantlay/quantlay-web-7d9f8b6c4-x2k9z to spark3', 'count': 1}],
    };

/// One Warning event on the crash-looping pod.
Map<String, dynamic> eventJson() => {'at': '2026-10-02T09:14:50Z', 'type': 'Warning', 'reason': 'BackOff', 'object': 'Pod/quantlay-web-7d9f8b6c4-x2k9z', 'message': 'Back-off restarting failed container', 'count': 3};

/// An ask as the store serves it: the typed action, its dry run, the console card's words.
Map<String, dynamic> askJson({String kind = 'restart', Map<String, dynamic> params = const {}, String reason = 'cells stuck', String ticket = 'CHG-7', String status = 'proposed', Map<String, dynamic>? receipt, Map<String, dynamic>? pr, String? error}) => {
      'id': 'ask_1',
      'kind': kind,
      'target': {'kind': 'deployment', 'namespace': 'quantlay', 'name': 'quantlay-web'},
      'params': params,
      'reason': reason,
      'ticket': ticket,
      'actor': {'email': 'owner@quantlay.world', 'via': 'cloudflare-access'},
      'status': status,
      'path': kind == 'restart' ? 'operator' : 'pr',
      'dryRun': kind == 'restart'
          ? {
              'summary': 'rolling restart of 2 pods of quantlay/quantlay-web (RollingUpdate, maxSurge 25%, maxUnavailable 25%)', 'risk': 'low', 'path': 'operator', 'flux': 'the restartedAt annotation is not owned by Flux; nothing to merge',
              'lines': ['quantlay-web-7d9f8b6c4-x2k9z · spark3 · restarts 3 · last CrashLoopBackOff', 'quantlay-web-7d9f8b6c4-q7m2p · spark1 · restarts 0'], 'expectedMinutes': 2,
            }
          : {
              'summary': 'scale quantlay/quantlay-web 2 → ${params['replicas']} replicas', 'risk': 'low', 'path': 'pr', 'flux': 'replicas: ${params['replicas']} in k8s/quantlay/web.yaml; Flux applies on merge',
              'lines': ['memory per pod (limits) 0.5 GB · delta +0.5 GB', 'nodes with room above the 40 GB gate: spark1, spark3', 'ceiling 4'], 'diff': {'file': 'k8s/quantlay/web.yaml', 'from': 'replicas: 2', 'to': 'replicas: ${params['replicas']}'}, 'from': 2, 'to': params['replicas'],
            },
      'pr': pr,
      'receipt': receipt,
      'error': error,
      'proposedAt': 1759395900.0,
      'decidedAt': status == 'proposed' ? null : 1759396000.0,
      'decidedBy': status == 'proposed' ? null : {'email': 'owner@quantlay.world'},
      'executedAt': status == 'executed' ? 1759396000.0 : null,
      'who': 'console',
      'request': '${kind[0].toUpperCase()}${kind.substring(1)} quantlay/quantlay-web${kind == 'scale' ? ' → ${params['replicas']} replicas' : ''}',
      'why': '$reason · $ticket',
    };

/// One row of the audit.
Map<String, dynamic> auditJson({required int seq, required num at, required String kind, required String summary}) => {'seq': seq, 'at': at, 'kind': kind, 'actor': 'owner@quantlay.world', 'workload': 'quantlay/quantlay-web', 'ref': 'ask_1', 'summary': summary, 'detail': <String, dynamic>{}};

/// The `ml` block of `GET /api/estate` (the ML workspace, read by the ops service through
/// Dagster's GraphQL API on the webserver) with the values Dagster held on 2026-10-02: the lab
/// location LOADED, the prod one declared but not deployed (its code server unreachable); four
/// nflverse_ingest runs newest first (one SUCCESS of 16.3 s launched by first-run-check, three
/// FAILUREs, the scheduled one in pool `ingest`); pools gpu/ingest/refresh at 0/1 under a
/// 3-run queue; `nflverse_snapshot` materialized with its check SUCCEEDED and ten `nflverse/*`
/// assets never materialized; the RUNNING schedule with its five UTC crons and the next tick at
/// 07:20Z. The read was at 06:54Z, so the runs read 5m, 20m, 33m and 1h 4m ago.
///
/// Keys assumed (every one optional on the client): `uiUrl`, `readAt`, `error`,
/// `locations[] {name, env, status, error, deployed, url}`, `runs[] {id, id8, job, status,
/// location, env, startedAt, endedAt, durationS, pool, schedule, launchedBy, url}`, `counts
/// {queued, running, succeeded24h, failed24h}`, `pools[] {pool, limit, running, queued}`,
/// `maxConcurrentRuns`, `assets[] {key, group, location, lastMaterializedAt, lastRunId,
/// partition, minutesLate, checks[] {name, status}, url}`, `schedules[] {name, location, cron[],
/// timezone, status, nextTickAt}`, `sensors[] {name, location, status}`.
Map<String, dynamic> mlJson() {
  const String ui = 'https://ml.quantlay.world';
  Map<String, dynamic> run(String id, String status, num startedAt, num endedAt, {String? pool, String? schedule, String? launchedBy}) => {
        'id': id, 'id8': id.substring(0, 8), 'job': 'nflverse_ingest', 'status': status, 'location': 'quantmodel-lab', 'env': 'lab',
        'startedAt': startedAt, 'endedAt': endedAt, 'durationS': ((endedAt - startedAt) * 1000).round() / 1000, 'pool': pool, 'schedule': schedule, 'launchedBy': launchedBy, 'url': '$ui/runs/$id',
      };
  Map<String, dynamic> never(String name) => {
        'key': 'nflverse/$name', 'group': 'nflverse', 'location': 'quantmodel-lab', 'lastMaterializedAt': null, 'lastRunId': null, 'partition': null, 'minutesLate': null, 'checks': <Object>[], 'url': '$ui/assets/nflverse/$name',
      };
  return {
    'uiUrl': ui,
    'readAt': 1790924040.0,
    'error': null,
    'locations': [
      {'name': 'quantmodel-lab', 'env': 'lab', 'status': 'LOADED', 'error': null, 'deployed': true, 'url': '$ui/locations/quantmodel-lab'},
      {'name': 'quantmodel-prod', 'env': 'prod', 'status': 'ERROR', 'error': 'DagsterUserCodeUnreachableError: Could not reach user code server. gRPC Error code: UNAVAILABLE', 'deployed': false, 'url': '$ui/locations/quantmodel-prod'},
    ],
    'runs': [
      run('ed8c119d-1f7a-4b46-8744-f9142df40d4f', 'SUCCESS', 1790923724.471115, 1790923740.7282, launchedBy: 'first-run-check'),
      run('2e132acd-f657-4684-9f8a-c565aadd91f1', 'FAILURE', 1790922836.145488, 1790922842.434177, launchedBy: 'first-run-check'),
      run('e7c07af7-bec5-4b22-af8c-80c9f41f90e5', 'FAILURE', 1790922050.239535, 1790922056.424221, pool: 'ingest', schedule: 'nflverse_ingest_on_update_times'),
      run('41673aeb-495c-4b44-8754-4aac420a23a6', 'FAILURE', 1790920193.794317, 1790920193.794317, launchedBy: 'first-run-check'),
    ],
    'counts': {'queued': 0, 'running': 0, 'succeeded24h': 1, 'failed24h': 3},
    'pools': [
      {'pool': 'gpu', 'limit': 1, 'running': 0, 'queued': 0},
      {'pool': 'ingest', 'limit': 1, 'running': 0, 'queued': 0},
      {'pool': 'refresh', 'limit': 1, 'running': 0, 'queued': 0},
    ],
    'maxConcurrentRuns': 3,
    'assets': [
      for (final name in ['depth_charts_2026', 'ftn_charting_2026', 'games', 'injuries_2026', 'officials']) never(name),
      {
        'key': 'nflverse_snapshot', 'group': 'nflverse', 'location': 'quantmodel-lab', 'lastMaterializedAt': 1790923735.916, 'lastRunId': 'ed8c119d-1f7a-4b46-8744-f9142df40d4f', 'partition': null, 'minutesLate': null,
        'checks': [{'name': 'snapshot_holds_current_releases', 'status': 'SUCCEEDED'}], 'url': '$ui/assets/nflverse_snapshot',
      },
      for (final name in ['play_by_play_2026', 'players', 'roster_2026', 'roster_weekly_2026', 'snap_counts_2026']) never(name),
    ],
    'schedules': [
      {'name': 'nflverse_ingest_on_update_times', 'location': 'quantmodel-lab', 'cron': ['20 0,6,12,18 * * *', '20 7 * * *', '20 4 * * *', '0 21 * * 0', '20 10 * * *'], 'timezone': 'UTC', 'status': 'RUNNING', 'nextTickAt': 1790925600.0},
    ],
    'sensors': <Object>[],
  };
}

/// [liveEstateJson] with the ML workspace: the `ml` block ([ml], or [mlJson] by default; pass
/// `withMl: false` for none), the four `ns:ml` nodes the service discovers (the Dagster webserver
/// and daemon, its Postgres, the lab code location) in an `NS · ML` box with their flows, and the
/// webserver's RUN FAILED alert.
Map<String, dynamic> liveEstateWithMlJson({Map<String, dynamic>? ml, bool withMl = true}) {
  final Map<String, dynamic> j = liveEstateJson();
  Map<String, dynamic> node(String name, String type, String kind, double x, double y, String headline) => {
        'id': 'k8s:ml/$name', 'name': name, 'type': type, 'group': 'ns:ml', 'vendor': 'k3s', 'x': x, 'y': y, 'env': 'shared', 'owner': 'platform', 'path': 'K3S › NS · ML', 'cost': 0.0,
        'kind': kind, 'tier': 'platform', 'status': 'OK', 'detail': 'restarts 0 · by hand · spark1', 'slo': null,
        'reading': {'thr': null, 'p99': null, 'err': null, 'sat': 0.126, 'breakerOpen': false, 'headline': {'label': 'mem', 'value': headline}},
        'fleet': {'size': 1, 'what': '${kind.toLowerCase()} pods', 'bad': 0},
        'workload': {'kind': kind.toLowerCase(), 'namespace': 'ml', 'name': name},
        'runbook': [
          {'step': 'Show pods and recent events', 'kind': 'READ'},
          {'step': 'Rolling restart', 'kind': 'ACTION', 'action': {'kind': 'restart'}},
        ],
        'pods': [{'name': '$name-0', 'node': 'spark1', 'ready': true, 'restarts': 0}],
      };
  // New lists: the literals above are typed narrower than what joins them.
  j['nodes'] = <Object?>[
    ...(j['nodes'] as List),
    node('dagster-dagster-webserver', 'CONTAINERS', 'Deployment', 780, 180, '13%'),
    node('dagster-daemon', 'CONTAINERS', 'Deployment', 900, 180, '13%'),
    node('dagster-postgresql', 'DATABASE', 'StatefulSet', 840, 320, '3%'),
    node('quantmodel-lab', 'CONTAINERS', 'Deployment', 1020, 180, '7%'),
  ];
  j['edges'] = <Object?>[
    ...(j['edges'] as List),
    {'from': 'k8s:ml/dagster-dagster-webserver', 'to': 'k8s:ml/dagster-postgresql', 'kind': 'traffic'},
    {'from': 'k8s:ml/dagster-daemon', 'to': 'k8s:ml/dagster-postgresql', 'kind': 'traffic'},
  ];
  j['boundaries'] = <Object?>[...(j['boundaries'] as List), {'kind': 'namespace', 'label': 'NS · ML', 'x': 680, 'y': 60, 'w': 480, 'h': 400}];
  j['alerts'] = <Object?>[...(j['alerts'] as List), {'node': 'k8s:ml/dagster-dagster-webserver', 'chip': 'RUN FAILED · NFLVERSE_INGEST (LAB)', 'sentence': 'nflverse_ingest failed in lab (run 2e132acd, STEP_FAILURE)'}];
  if (withMl) j['ml'] = ml ?? mlJson();
  return j;
}

/// The `lake` block of `GET /api/estate` (the data lake: Garage S3 in namespace datalake, read by
/// the ops service through Garage's admin API v2 and an S3 listing) with the values Garage held on
/// 2026-10-02: healthy, 2/2 nodes and 256/256 partitions; garage-0 (zone spark1) and garage-1
/// (zone spark3) up, Garage v2.4.1, layout capacity 50 GB each, their data on the hosts'
/// local-path filesystems (1.0 TB free of 4.0 TB, about 1.3 TiB free of 3.7 TiB); the five buckets
/// bootstrap.py made, all still empty, with their grants; no pollers yet; the in-cluster S3
/// endpoint and the two transitional LAN ones. The read was at 09:15Z, as the estate's `at`.
///
/// Keys assumed (every one optional on the client): `readAt`, `error`, `health {status,
/// knownNodes, connectedNodes, storageNodes, storageNodesUp, partitions, partitionsQuorum,
/// partitionsAllOk}`, `nodes[] {hostname, zone, isUp, capacity, dataAvailable, dataTotal,
/// metaAvailable, metaTotal, version, lastSeenSecsAgo}`, `buckets[] {name, objects, bytes,
/// unfinishedUploads, created, lastWrite, grants[] {key, read, write, owner}, prefixes[] {prefix,
/// objects, bytes, lastModified, truncated}}`, `pollers[] {name, namespace, schedule, suspended,
/// lastScheduleAt, lastSuccessAt, active, lastJob {name, status, startedAt, finishedAt, durationS}
/// | null, late}`, `endpoints {inCluster, region, lan[], lanTransitional}`. Times are epoch
/// seconds (an ISO stamp reads too; `created` is one here).
Map<String, dynamic> lakeJson() {
  const double at = 1790932500.0;
  Map<String, dynamic> grant(String key, {bool write = false}) => {'key': key, 'read': true, 'write': write, 'owner': false};
  Map<String, dynamic> bucket(String name, List<Map<String, dynamic>> grants) => {
        'name': name, 'objects': 0, 'bytes': 0, 'unfinishedUploads': 0, 'created': '2026-10-02T08:36:00Z', 'lastWrite': null, 'grants': grants, 'prefixes': <Object>[],
      };
  return {
    'readAt': at,
    'error': null,
    'health': {'status': 'healthy', 'knownNodes': 2, 'connectedNodes': 2, 'storageNodes': 2, 'storageNodesUp': 2, 'partitions': 256, 'partitionsQuorum': 256, 'partitionsAllOk': 256},
    'nodes': [
      {'hostname': 'garage-0', 'zone': 'spark1', 'isUp': true, 'capacity': 50000000000, 'dataAvailable': 1032887017472, 'dataTotal': 4031871553536, 'metaAvailable': 1032887017472, 'metaTotal': 4031871553536, 'version': 'v2.4.1', 'lastSeenSecsAgo': null},
      {'hostname': 'garage-1', 'zone': 'spark3', 'isUp': true, 'capacity': 50000000000, 'dataAvailable': 1429365116108, 'dataTotal': 4068193022771, 'metaAvailable': 1429365116108, 'metaTotal': 4068193022771, 'version': 'v2.4.1', 'lastSeenSecsAgo': null},
    ],
    'buckets': [
      bucket('bronze', [grant('sources-poller', write: true), grant('ml-lab'), grant('ml-prod'), grant('host-transitional'), grant('console-reader')]),
      bucket('silver-lab', [grant('ml-lab', write: true), grant('console-reader')]),
      bucket('silver-prod', [grant('ml-prod', write: true), grant('console-reader')]),
      bucket('gold-lab', [grant('ml-lab', write: true), grant('console-reader')]),
      bucket('gold-prod', [grant('ml-prod', write: true), grant('console-reader')]),
    ],
    'pollers': <Object>[],
    'endpoints': {'inCluster': 'http://s3.datalake.svc.cluster.local', 'region': 'garage', 'lan': ['http://10.10.12.1:31900', 'http://10.10.13.2:31900'], 'lanTransitional': true},
  };
}

/// [lakeJson] with data and pollers: bronze holds 250 objects (968 MB, last written 4 min before
/// the read) under two prefixes, sent in the listing's order: `nflverse/snapshots/` (10 objects,
/// 950 MB, 2h 3m before) and `odds/2026/` (240 objects, 18 MB, 4 min before). The `odds` poller
/// runs every 10 min: scheduled 09:10Z, its Job SUCCEEDED in 12 s, its last success 4 min before
/// the read. The `nflverse-mirror` poller (`20 7 * * *`) FAILED its 07:20Z Job in 3.4 s and has
/// never succeeded.
Map<String, dynamic> lakeRichJson() {
  final Map<String, dynamic> j = lakeJson();
  final double at = j['readAt'] as double;
  final Map<String, dynamic> bronze = (j['buckets'] as List).first as Map<String, dynamic>;
  bronze['objects'] = 250;
  bronze['bytes'] = 968000000;
  bronze['lastWrite'] = at - 240;
  bronze['prefixes'] = <Object>[
    {'prefix': 'nflverse/snapshots/', 'objects': 10, 'bytes': 950000000, 'lastModified': at - 7380, 'truncated': false},
    {'prefix': 'odds/2026/', 'objects': 240, 'bytes': 18000000, 'lastModified': at - 240, 'truncated': false},
  ];
  j['pollers'] = <Object>[
    {
      'name': 'odds', 'namespace': 'datalake', 'schedule': '*/10 * * * *', 'suspended': false, 'lastScheduleAt': at - 300, 'lastSuccessAt': at - 240, 'active': 0,
      'lastJob': {'name': 'odds-29848870', 'status': 'SUCCEEDED', 'startedAt': at - 252, 'finishedAt': at - 240, 'durationS': 12.0}, 'late': false,
    },
    {
      'name': 'nflverse-mirror', 'namespace': 'datalake', 'schedule': '20 7 * * *', 'suspended': false, 'lastScheduleAt': at - 6900, 'lastSuccessAt': null, 'active': 0,
      'lastJob': {'name': 'nflverse-mirror-29848760', 'status': 'FAILED', 'startedAt': at - 6890, 'finishedAt': at - 6886.6, 'durationS': 3.4}, 'late': false,
    },
  ];
  return j;
}

/// [liveEstateJson] with the data lake: the `lake` block ([lake], or [lakeJson] by default; pass
/// `withLake: false` for none), the three `ns:datalake` nodes the service discovers (the Garage
/// StatefulSet with its `stored` headline and two pods, the `odds` and `nflverse-mirror` poller
/// CronJobs with their `last run` headlines) in an `NS · DATALAKE` box on the platform band, the
/// pollers' writes into Garage, and the mirror's POLLER FAILED alert.
Map<String, dynamic> liveEstateWithLakeJson({Map<String, dynamic>? lake, bool withLake = true}) {
  final Map<String, dynamic> j = liveEstateJson();
  Map<String, dynamic> node(String name, String type, String kind, String image, double x, double y, Map<String, dynamic> headline, String detail, List<Map<String, dynamic>> pods) => {
        'id': 'k8s:datalake/$name', 'name': name, 'type': type, 'group': 'ns:datalake', 'vendor': '${kind.toLowerCase()} · $image', 'x': x, 'y': y, 'env': 'shared', 'owner': 'datalake',
        'path': 'K3S › NS · DATALAKE › ${kind.toUpperCase()} · ${name.toUpperCase()}', 'cost': 0.0, 'kind': kind, 'tier': 'platform', 'status': 'OK', 'detail': detail, 'slo': null,
        'reading': {'thr': null, 'p99': null, 'err': null, 'sat': null, 'breakerOpen': false, 'headline': headline},
        'fleet': {'size': pods.length, 'what': '${kind.toLowerCase()} pods', 'bad': 0},
        'workload': {'kind': kind.toLowerCase(), 'namespace': 'datalake', 'name': name},
        'runbook': [{'step': 'Show pods and recent events', 'kind': 'READ'}],
        'pods': pods,
      };
  j['nodes'] = <Object?>[
    ...(j['nodes'] as List),
    node('garage', 'OBJECT STORAGE', 'StatefulSet', 'garage', 760, 570, {'label': 'stored', 'value': '1.2 GB · 340 obj'}, 'restarts 0 · spark1', [
      {'name': 'garage-0', 'node': 'spark1', 'ready': true, 'restarts': 0},
      {'name': 'garage-1', 'node': 'spark3', 'ready': true, 'restarts': 0},
    ]),
    node('odds', 'CONTAINERS', 'CronJob', 'odds-poller', 900, 570, {'label': 'last run', 'value': '4m ago'}, 'every 10 min · last success 4m ago · SUCCEEDED', <Map<String, dynamic>>[]),
    node('nflverse-mirror', 'OBJECT STORAGE', 'CronJob', 'nflverse-mirror', 1040, 570, {'label': 'last run', 'value': '1h 55m ago'}, '20 7 * * * · no success yet · FAILED', <Map<String, dynamic>>[]),
  ];
  j['edges'] = <Object?>[
    ...(j['edges'] as List),
    {'from': 'k8s:datalake/odds', 'to': 'k8s:datalake/garage', 'kind': 'traffic'},
    {'from': 'k8s:datalake/nflverse-mirror', 'to': 'k8s:datalake/garage', 'kind': 'traffic'},
  ];
  j['boundaries'] = <Object?>[...(j['boundaries'] as List), {'kind': 'namespace', 'label': 'NS · DATALAKE', 'x': 680, 'y': 480, 'w': 480, 'h': 180}];
  j['alerts'] = <Object?>[...(j['alerts'] as List), {'node': 'k8s:datalake/nflverse-mirror', 'chip': 'POLLER FAILED · NFLVERSE-MIRROR', 'sentence': 'nflverse-mirror failed its last run (nflverse-mirror-29848760)'}];
  if (withLake) j['lake'] = lake ?? lakeJson();
  return j;
}

/// The cluster as the owner's screenshots of 2026-10-05 show it: three tunnels (prod, lab,
/// platform) feeding `quantlay`, `quantlay-lab` and `quantlay-ops`; the model arms, ML and the
/// lake they call; four namespaces with no line across (`agent-harness` as it runs now, the agent
/// server and its Postgres; `axis-learning`, `axis-learning-lab`, `home`); the platform's wells;
/// NATS at 45.6 messages a second with the two sealers and the two live jobs publishing and both
/// data services subscribing.
Map<String, dynamic> clusterEstateJson() {
  final Map<String, dynamic> j = liveEstateJson();
  Map<String, dynamic> node(String ns, String name, {String type = 'CONTAINERS', String kind = 'Deployment', String env = 'shared', String status = 'OK', double? thr, Map<String, dynamic>? headline, int pods = 1}) => {
        'id': 'k8s:$ns/$name', 'name': name, 'type': type, 'group': 'ns:$ns', 'vendor': 'k3s', 'x': 0, 'y': 0, 'env': env, 'owner': ns, 'path': 'K3S › NS · ${ns.toUpperCase()}', 'cost': 0.0,
        'kind': kind, 'tier': 'app', 'status': status, 'detail': '', 'slo': null,
        'reading': {'thr': thr, 'p99': null, 'err': null, 'sat': null, 'breakerOpen': false, 'headline': headline},
        'fleet': {'size': pods, 'what': 'pods', 'bad': 0},
        'workload': {'kind': kind.toLowerCase(), 'namespace': ns, 'name': name},
        'runbook': [{'step': 'Show pods and recent events', 'kind': 'READ'}],
        'pods': [for (int i = 0; i < pods; i++) {'name': '$name-$i', 'node': i.isEven ? 'spark1' : 'spark3', 'ready': true, 'restarts': 0}],
      };
  Map<String, dynamic> tunnel(String id, String name) => {
        'id': id, 'name': name, 'type': 'LOAD BALANCER', 'group': 'edge', 'vendor': 'Cloudflare Tunnel', 'x': 0, 'y': 0, 'env': 'prod', 'owner': 'platform', 'path': 'EDGE › TUNNEL', 'cost': 0.0, 'tier': 'edge',
        'reading': {'thr': null, 'p99': null, 'err': null, 'sat': null, 'headline': null}, 'fleet': {'size': 1, 'what': 'tunnel', 'bad': 0}, 'status': 'OK', 'detail': '', 'slo': null, 'workload': null,
      };
  const Map<String, dynamic> rps = {'label': 'rps', 'value': '0.13'};
  Map<String, dynamic> lastRun(String s) => {'label': 'last run', 'value': '$s s ago'};
  j['nodes'] = <Object?>[
    (j['nodes'] as List).first, // the zone
    tunnel('tunnel:quantlay', 'quantlay-prod'),
    tunnel('tunnel:quantlay-lab', 'quantlay-lab'),
    tunnel('tunnel:platform', 'quantlay-platform'),
    node('quantlay', 'cloudflared', type: 'LOAD BALANCER', env: 'prod', thr: 0.13, headline: rps, pods: 2),
    node('quantlay', 'quantlay-web', env: 'prod', thr: 0.13, headline: rps, pods: 2),
    node('quantlay', 'feed', env: 'prod', pods: 2),
    node('quantlay', 'mirror', type: 'OBJECT STORAGE', env: 'prod', headline: {'label': 'files', 'value': '0'}),
    node('quantlay', 'quantlay-scenario', type: 'DATABASE', env: 'prod'),
    node('quantlay', 'cloudflared-standby', type: 'LOAD BALANCER', env: 'prod', status: 'IDLE', pods: 0),
    node('quantlay', 'quantlay-data', env: 'prod', pods: 2),
    node('quantlay', 'quantlay-sealer', kind: 'CronJob', env: 'prod', headline: lastRun('15'), pods: 0),
    node('quantlay-lab', 'cloudflared', type: 'LOAD BALANCER', env: 'lab', pods: 2),
    node('quantlay-lab', 'quantlay-web', env: 'lab', pods: 2),
    node('quantlay-lab', 'mcp', env: 'lab'),
    node('quantlay-lab', 'session', env: 'lab'),
    node('quantlay-lab', 'quantlay-data', env: 'lab', pods: 2),
    node('quantlay-lab', 'desk', env: 'lab'),
    node('quantlay-lab', 'quantlay-sealer', kind: 'CronJob', env: 'lab', headline: lastRun('13'), pods: 0),
    node('quantlay-ops', 'cloudflared-platform', type: 'LOAD BALANCER', pods: 2),
    node('quantlay-ops', 'estate-console'),
    node('quantlay-ops', 'quantlay-ops'),
    node('quantlay-ops', 'prometheus', type: 'DATA PLATFORM'),
    node('quantlay-ops', 'estate-operator'),
    node('quantlay-ops', 'kube-state-metrics', type: 'DATA PLATFORM'),
    node('quantlay-ops', 'node-exporter', type: 'DATA PLATFORM', kind: 'DaemonSet', pods: 3),
    node('llm', 'vllm-omni', thr: 0.4, headline: {'label': 'p99', 'value': '685'}),
    node('llm', 'vllm-lightning', thr: 0.2, headline: {'label': 'p99', 'value': '495'}),
    node('ml', 'dagster-dagster-webserver', headline: {'label': 'runs 24h', 'value': '25'}),
    node('ml', 'quantmodel-lab', headline: lastRun('19')),
    node('ml', 'dagster-postgresql', type: 'DATABASE', headline: lastRun('3')),
    node('ml', 'dagster-daemon'),
    node('ml', 'quantlay-live-lab'),
    node('ml', 'quantmodel-prod', headline: lastRun('23')),
    node('ml', 'postgres-dump', kind: 'CronJob', pods: 0),
    node('ml', 'quantlay-live-prod'),
    node('datalake', 'garage', type: 'OBJECT STORAGE', kind: 'StatefulSet', headline: {'label': 'stored', 'value': '324 MB · 41 obj'}, pods: 2),
    node('datalake', 'odds-poller', kind: 'CronJob', headline: lastRun('4'), pods: 0),
    node('agent-harness', 'agent-server'),
    node('agent-harness', 'postgres', type: 'DATABASE'),
    node('axis-learning', 'axis-web', env: 'prod'),
    node('axis-learning', 'axis-postgres', type: 'DATABASE', env: 'prod', status: 'FAILING'),
    node('axis-learning', 'axis-postgres-backup', kind: 'CronJob', env: 'prod', pods: 0),
    node('axis-learning', 'lan-dns-spark1', env: 'prod', status: 'FAILING'),
    node('axis-learning', 'lan-dns-spark3', env: 'prod', status: 'FAILING'),
    node('axis-learning-lab', 'axis-web', env: 'lab'),
    node('axis-learning-lab', 'axis-postgres', type: 'DATABASE', env: 'lab', status: 'FAILING'),
    node('home', 'lan-dns-spark1'),
    node('home', 'lan-dns-spark3'),
    for (final n in ['runner-a', 'runner-b']) node('arc-runners', n),
    for (final n in ['source-controller', 'kustomize-controller']) node('flux-system', n),
    for (final n in ['registry', 'buildkitd']) node('infra', n),
    for (final n in ['coredns', 'metrics-server', 'local-path-provisioner', 'traefik', 'svclb']) node('kube-system', n),
    for (final n in ['linkerd-destination', 'linkerd-identity', 'linkerd-proxy-injector']) node('linkerd', n),
    for (final n in ['openbao', 'external-secrets', 'cert-manager', 'reflector', 'reloader']) node('shared-services', n),
    {
      ...node('infra', 'nats', type: 'QUEUE', kind: 'StatefulSet', thr: 45.6, headline: {'label': 'msg/s', 'value': '45.60'}, pods: 3),
      'id': 'nats',
    },
  ];
  Map<String, String> edge(String from, String to, [String kind = 'traffic']) => {'from': from, 'to': to, 'kind': kind};
  j['edges'] = <Object?>[
    edge('tunnel:quantlay', 'k8s:quantlay/cloudflared'),
    edge('tunnel:quantlay-lab', 'k8s:quantlay-lab/cloudflared'),
    edge('tunnel:platform', 'k8s:quantlay-ops/cloudflared-platform'),
    edge('k8s:quantlay/cloudflared', 'k8s:quantlay/quantlay-web'),
    edge('k8s:quantlay/quantlay-web', 'k8s:quantlay/feed'),
    edge('k8s:quantlay/quantlay-web', 'k8s:quantlay/quantlay-data'),
    edge('k8s:quantlay/mirror', 'k8s:quantlay/quantlay-data'),
    edge('k8s:quantlay/quantlay-data', 'k8s:llm/vllm-omni'),
    edge('k8s:quantlay/quantlay-sealer', 'k8s:llm/vllm-lightning'),
    edge('k8s:quantlay-lab/cloudflared', 'k8s:quantlay-lab/quantlay-web'),
    edge('k8s:quantlay-lab/quantlay-web', 'k8s:quantlay-lab/mcp'),
    edge('k8s:quantlay-lab/quantlay-data', 'k8s:ml/dagster-dagster-webserver'),
    edge('k8s:quantlay-ops/cloudflared-platform', 'k8s:quantlay-ops/estate-console'),
    edge('k8s:quantlay-ops/prometheus', 'k8s:quantlay-ops/kube-state-metrics'),
    edge('k8s:quantlay-ops/estate-operator', 'k8s:ml/dagster-daemon'),
    edge('k8s:ml/dagster-dagster-webserver', 'k8s:ml/dagster-postgresql'),
    edge('k8s:ml/dagster-daemon', 'k8s:ml/dagster-postgresql'),
    edge('k8s:ml/dagster-postgresql', 'k8s:ml/postgres-dump'),
    edge('k8s:axis-learning/axis-web', 'k8s:axis-learning/axis-postgres'),
    edge('k8s:axis-learning-lab/axis-web', 'k8s:axis-learning-lab/axis-postgres'),
    edge('k8s:agent-harness/agent-server', 'k8s:agent-harness/postgres'),
  ];
  j['lake'] = lakeJson();
  for (final b in (j['lake'] as Map)['buckets'] as List) {
    final Map<String, dynamic> bucket = b as Map<String, dynamic>;
    bucket['bytes'] = switch (bucket['name']) { 'gold-lab' || 'gold-prod' => 63000000, 'bronze' => 198000000, _ => 0 };
    bucket['objects'] = bucket['bytes'] == 0 ? 0 : 12;
  }
  return j;
}
