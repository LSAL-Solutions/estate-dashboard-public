import 'package:estate_dashboard/console/model/estate_data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  test('the live estate parses the new map, edges, alerts, delivery and null readings', () {
    final Estate e = Estate.fromJson(liveEstateJson());
    expect(e.isFixture, isFalse);
    expect(e.board, const Size(1200, 900));
    expect(e.pitch, const Size(120, 108));
    expect(e.mapLegend, contains('NOT MEASURED'));

    // Both edge shapes: objects with a kind, pairs as traffic.
    expect(e.edges.length, 6);
    expect(e.edges[2].kind, 'lookup');
    expect(e.edges[3].from, 'etcd');
    expect(e.edges[3].kind, 'traffic');
    expect(e.edges[5].kind, 'settle');

    // Readings the service did not measure are not known.
    final ServiceNode etcd = e.nodes.firstWhere((n) => n.id == 'etcd');
    expect(etcd.reading.thrKnown, isFalse);
    expect(etcd.reading.p99Known, isFalse);
    expect(etcd.reading.errKnown, isFalse);
    expect(etcd.reading.satKnown, isFalse);
    final ServiceNode edge = e.nodes.firstWhere((n) => n.id == 'edge');
    expect(edge.reading.thrKnown, isTrue);
    expect(edge.reading.p99Known, isFalse);
    expect(edge.reading.satKnown, isFalse);

    // The service's alert list is the list: two map nodes and one cluster node alert; the
    // degraded cloudflared does not.
    expect(e.alerts, hasLength(4));
    expect(e.nodes.where((n) => n.alerting).map((n) => n.id), ['web', 'etcd']);
    expect(e.nodes.firstWhere((n) => n.id == 'cf').alerting, isFalse);

    // Group, workload and runbook come down.
    final ServiceNode web = e.nodes.firstWhere((n) => n.id == 'web');
    expect(web.group, 'ns:quantlay');
    expect(web.namespace, 'quantlay');
    expect(web.workload?.name, 'quantlay-web');
    expect(web.workload?.container, 'nginx');
    expect(web.runbook.map((s) => s.kind), ['READ', 'ACTION']);
    expect(web.runbook[1].action, 'restart');
    expect(etcd.runbook, isEmpty);

    // Delivery as an object keeps the days and carries the rest.
    expect(e.delivery, hasLength(1));
    expect(e.deliveryPrs.single['number'], 12);
    expect(e.deliveryReadAt, '2026-10-02T09:15:00+00:00');
    expect(e.deliveryError, isNull);
    expect(e.boundaries, hasLength(7));
  });

  test('the cluster nodes, pods, kinds, tiers, headlines, the grid and the tier bands parse', () {
    final Estate e = Estate.fromJson(liveEstateJson());

    // k8s.nodeOrder and k8s.nodes[name]: every field, in the strip's order.
    expect(e.nodeOrder, ['spark1', 'spark2', 'spark3']);
    expect(e.k8sNodeList.map((n) => n.name), ['spark1', 'spark2', 'spark3']);
    final K8sNode spark1 = e.k8sNodes['spark1']!;
    expect(spark1.id, 'node:spark1');
    expect(spark1.ready, isTrue);
    expect(spark1.ip, '10.10.12.1');
    expect(spark1.version, 'v1.33.4+k3s1');
    expect(spark1.net, {'policy': 'ok'});
    expect(spark1.roles, ['control-plane', 'etcd']);
    expect(spark1.roleBadge, 'CONTROL PLANE');
    expect(spark1.cpuAllocatable, 20);
    expect(spark1.memTotalGb, 121);
    expect(spark1.memAvailableGb, 36);
    expect(spark1.memRequestsGb, 12);
    expect(spark1.diskFreeGb, 1800);
    expect(spark1.diskTotalGb, 3600);
    expect(spark1.diskRead, isTrue);
    expect(spark1.pods, 14);
    expect(spark1.arm, 'omni');
    expect(spark1.localPathGb, 42);
    expect(spark1.color, 0);
    expect(spark1.pressureFlags, isEmpty);
    expect(spark1.alerts, isEmpty);
    final K8sNode spark2 = e.k8sNodes['spark2']!;
    expect(spark2.voterOnly, isTrue);
    expect(spark2.roleBadge, 'VOTER ONLY');
    expect(spark2.taints, [('quantlay.world/no-workloads', 'NoSchedule')]);
    expect(spark2.arm, isNull);
    final K8sNode spark3 = e.k8sNodes['spark3']!;
    expect(spark3.memoryPressure, isTrue);
    expect(spark3.pressureFlags, ['MEMORY PRESSURE']);
    expect(spark3.diskRead, isFalse);
    expect(spark3.net, {'policy': 'degraded'});
    // The alert whose node is node:spark3 lands on the node.
    expect(spark3.alerts, [('MEMORY PRESSURE · SPARK3', 'spark3 reports memory pressure')]);
    expect(spark3.alerting, isTrue);

    // Each map node: kind, pods, tier, headline.
    final ServiceNode web = e.nodes.firstWhere((n) => n.id == 'web');
    expect(web.kind, 'Deployment');
    expect(web.caption, 'DEPLOYMENT');
    expect(web.tier, 'app');
    expect(web.pods, hasLength(2));
    expect(web.pods![0].node, 'spark3');
    expect(web.pods![0].ready, isFalse);
    expect(web.pods![0].restarts, 3);
    expect(web.runsOn('spark1'), isTrue);
    expect(web.runsOn('spark2'), isFalse);
    expect(web.reading.headlineKnown, isTrue);
    expect(web.reading.headline, ('sat', '31%'));
    // A null headline is known and empty; a node without the key keeps the station readings.
    final ServiceNode dns = e.nodes.firstWhere((n) => n.id == 'dns');
    expect(dns.reading.headlineKnown, isTrue);
    expect(dns.reading.headline, isNull);
    final ServiceNode edge = e.nodes.firstWhere((n) => n.id == 'edge');
    expect(edge.reading.headlineKnown, isFalse);
    expect(edge.kind, isNull);
    expect(edge.pods, isNull);
    expect(edge.caption, 'DNS');
    // A numeric headline value reads as words.
    expect(Reading.headlineFromJson({'label': 'p99', 'value': 212}), ('p99', '212'));
    expect(Reading.headlineFromJson({'label': 'p99', 'value': 0.5}), ('p99', '0.50'));
    expect(Reading.headlineFromJson({'label': 'p99', 'value': null}), isNull);
    expect(Reading.headlineFromJson('p99'), isNull);

    // The tunnel edge-box node and the tier bands.
    final ServiceNode tunnel = e.nodes.firstWhere((n) => n.id == 'tunnel:quantlay');
    expect(tunnel.type, 'LOAD BALANCER');
    expect(tunnel.vendor, 'Cloudflare Tunnel');
    expect(tunnel.tier, 'edge');
    expect(e.boundaries.where((b) => b.kind == 'tier').map((b) => b.label), ['APPS', 'PLATFORM', 'CONTROL PLANE']);
    expect(e.boundaries.firstWhere((b) => b.label == 'NS · QUANTLAY').namespace, 'quantlay');
    expect(e.boundaries.firstWhere((b) => b.label == 'APPS').namespace, isNull);
    expect(e.tiers, ['edge', 'app', 'platform', 'control']);
    expect(e.grid?.cols, 4);
    expect(e.grid?.gutter, 20);

    // The static reads.
    EstateData.current = e;
    addTearDown(() => EstateData.current = Estate.fixtures);
    expect(EstateData.k8sNodes.map((n) => n.name), ['spark1', 'spark2', 'spark3']);
    expect(EstateData.k8sNode('node:spark2')?.name, 'spark2');
    expect(EstateData.k8sNode('spark2')?.name, 'spark2');
    expect(EstateData.k8sNode('web'), isNull);
    expect(EstateData.nodeOrNull('node:spark2'), isNull);
    expect(EstateData.has('node:spark2'), isTrue);
    expect(EstateData.has('web'), isTrue);
    expect(EstateData.has('nope'), isFalse);
  });

  test('without the additions nothing changes: no strip, no pods, station readings, no tiers', () {
    final Map<String, dynamic> j = liveEstateJson()..remove('k8s');
    (j['map'] as Map<String, dynamic>)
      ..remove('grid')
      ..remove('tiers');
    for (final n in j['nodes'] as List) {
      (n as Map<String, dynamic>)
        ..remove('kind')
        ..remove('pods')
        ..remove('tier');
      (n['reading'] as Map<String, dynamic>).remove('headline');
    }
    (j['boundaries'] as List).removeWhere((b) => (b as Map)['kind'] == 'tier');
    final Estate e = Estate.fromJson(j);
    expect(e.k8sNodeList, isEmpty);
    expect(e.nodeOrder, isEmpty);
    expect(e.tiers, isEmpty);
    expect(e.grid, isNull);
    expect(e.boundaries, hasLength(4));
    for (final n in e.nodes) {
      expect(n.kind, isNull);
      expect(n.pods, isNull);
      expect(n.tier, isNull);
      expect(n.reading.headlineKnown, isFalse);
      expect(n.caption, n.type);
    }
    // A node alert with no node record still parses; the node is simply not on the strip.
    expect(e.alerts, hasLength(4));
    // nodeOrder alone makes bare cards.
    final Estate bare = Estate.fromJson(liveEstateJson()..['k8s'] = {'nodeOrder': ['spark9']});
    expect(bare.k8sNodeList.single.name, 'spark9');
    expect(bare.k8sNodeList.single.ready, isNull);
    expect(bare.k8sNodeList.single.readyWords, 'not read');
    // A node record that is not a map is skipped.
    final Estate odd = Estate.fromJson(liveEstateJson()..['k8s'] = {'nodes': {'spark1': 'down', 'spark2': {'ready': false}}});
    expect(odd.k8sNodeList.map((n) => n.name), ['spark2']);
    expect(odd.k8sNodeList.single.ready, isFalse);
  });

  test('the old shapes still parse: pairs, a list of delivery days, no map, no alerts', () {
    final Map<String, dynamic> j = liveEstateJson()
      ..['edges'] = [
        ['edge', 'cf'],
      ]
      ..['delivery'] = [
        {'at': 1, 'merged': 1, 'failed': 1},
      ]
      ..remove('map')
      ..remove('alerts');
    final Estate e = Estate.fromJson(j);
    expect(e.board, const Size(844, 616));
    expect(e.pitch, const Size(60, 80));
    expect(e.mapLegend, isNull);
    expect(e.edges.single.kind, 'traffic');
    expect(e.delivery.single.failed, 1);
    expect(e.deliveryPrs, isEmpty);
    expect(e.alerts, isNull);
    // Without a list the nodes derive their own alerts from status and readings.
    expect(e.nodes.firstWhere((n) => n.id == 'cf').alerting, isTrue);
    expect(e.nodes.firstWhere((n) => n.id == 'etcd').alerting, isFalse);
    expect(e.k8sNodes['spark3']!.alerts, isEmpty);
  });

  test('a boundary with a missing number does not throw', () {
    final Boundary b = Boundary.fromJson({'kind': 'namespace', 'label': 'NS · X'});
    expect(b.w, 0);
  });
}
