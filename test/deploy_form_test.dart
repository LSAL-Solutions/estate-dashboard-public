import 'dart:convert';

import 'package:estate_dashboard/console/console_state.dart';
import 'package:estate_dashboard/console/model/deploy_form.dart';
import 'package:estate_dashboard/console/model/deploys.dart';
import 'package:estate_dashboard/console/model/estate_data.dart';
import 'package:estate_dashboard/console/model/live_estate.dart';
import 'package:estate_dashboard/console/overlays/deploy_sheet.dart';
import 'package:estate_dashboard/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

ConsoleState stateOf(WidgetTester tester) => tester.widget<ConsoleScope2>(find.byType(ConsoleScope2)).notifier!;

Finder field(String hint) => find.byWidgetPredicate((w) => w is TextField && w.decoration?.hintText == hint);

/// The files the service renders for whoami into a new namespace `sandbox`, reached on the LAN.
const Map<String, String> whoamiFiles = {
  'platform/sandbox/00-namespace.yaml': 'apiVersion: v1\nkind: Namespace\nmetadata:\n  name: sandbox\n',
  'platform/sandbox/10-networkpolicies.yaml': 'kind: NetworkPolicy\n',
  'platform/sandbox/kustomization.yaml': 'resources: [00-namespace.yaml, 10-networkpolicies.yaml]\n',
  'platform/kustomization.yaml': 'resources: [home, sandbox]\n',
  'apps/whoami/base/whoami.yaml': 'kind: Deployment\nmetadata:\n  name: whoami\n',
  'apps/whoami/base/kustomization.yaml': 'resources: [whoami.yaml]\n',
  'apps/whoami/overlays/shared/kustomization.yaml': 'images:\n- name: traefik/whoami\n  digest: sha256:b2c3\n',
  'platform/flux/gotk-sync.yaml': 'kind: Kustomization\n',
  'platform/home/30-lan-dns.yaml': 'whoami 60 IN A 192.168.4.86\n',
};

/// The ops service's deploy routes: options, the preview (Roon's image refused as amd64-only, any
/// other rendered), the ask, and its approval opening PR #7.
class DeployOps {
  final List<http.Request> requests = [];
  late final MockClient client = MockClient((request) async {
    requests.add(request);
    http.Response json(Object body, [int status = 200]) => http.Response(jsonEncode(body), status, headers: const {'content-type': 'application/json'});
    final Map<String, dynamic> body = request.body.isEmpty ? const {} : (jsonDecode(request.body) as Map).cast<String, dynamic>();
    switch (request.url.path) {
      case '/api/whoami':
        return json({'email': 'owner@quantlay.world', 'via': 'cloudflare-access', 'writer': true});
      case '/api/ops/deploy/options':
        return json({
          'namespaces': ['home', 'ml', 'quantlay'],
          'nodes': [
            {'name': 'spark1', 'arch': 'arm64', 'schedulable': true, 'lanIp': '192.168.4.86'},
            {'name': 'spark2', 'arch': 'arm64', 'schedulable': false},
            {'name': 'spark3', 'arch': 'arm64', 'schedulable': true, 'lanIp': '192.168.4.55'},
          ],
          'services': ['datalake/garage', 'ml/dagster-webserver'],
          'hostPorts': ['192.168.4.86:80', '192.168.4.86:53'],
          'lanCidr': '192.168.4.0/24',
        });
      case '/api/ops/deploy/preview':
        final Map<String, dynamic> service = ((body['blueprint'] as Map)['service'] as Map).cast<String, dynamic>();
        if (service['image'].toString().contains('roonserver')) {
          return json({
            'summary': 'refused',
            'risk': 'high',
            'refusals': [
              {'code': 'IMAGE_ARCH_UNSCHEDULABLE', 'detail': 'ghcr.io/roonlabs/roonserver runs on linux/amd64 only; every schedulable node is arm64'},
            ],
            'files': <String, String>{},
          });
        }
        return json({
          'summary': 'deploy whoami into the new namespace sandbox on spark1, reached at http://whoami.home',
          'risk': 'low',
          'path': 'pr',
          'refusals': <Object>[],
          'warnings': <Object>[],
          'lines': ['add platform/sandbox/00-namespace.yaml', 'node spark1 · arm64 · 192.168.4.86'],
          'files': whoamiFiles,
          'base': {'platform/kustomization.yaml': 'resources: [home]\n', 'platform/flux/gotk-sync.yaml': '', 'platform/home/30-lan-dns.yaml': '', 'apps/whoami/base/whoami.yaml': null},
          'node': 'spark1',
          'lanIp': '192.168.4.86',
          'image': {'name': 'traefik/whoami', 'digest': 'sha256:b2c3', 'platform': 'linux/arm64'},
          'flux': 'Flux Kustomization whoami (after platform) applies apps/whoami/overlays/shared into sandbox',
        });
      case '/api/ops/drafts/deploy':
        final bool roon = body['text'].toString().contains('roon');
        return json({
          'blueprint': roon
              ? {
                  'namespace': {'name': 'music', 'create': true, 'tier': 'app'},
                  'service': {'name': 'roon', 'image': 'ghcr.io/roonlabs/roonserver:latest', 'ports': <Object>[], 'replicas': 1, 'env': {'TZ': 'America/New_York'}, 'secrets': <Object>[],
                    'volumes': [{'name': 'state', 'mount_path': '/Roon', 'size_gi': 20}], 'size': 'M', 'node': null, 'health': null, 'run_as': 0, 'host_network': true},
                  'reach': {'kind': 'lan', 'ports': <Object>[]},
                  'isolation': {'internet': true, 'talks_to': <Object>[]},
                }
              : {
                  'namespace': {'name': 'sandbox', 'create': true, 'tier': 'app'},
                  'service': {'name': 'whoami', 'image': 'traefik/whoami:v1.10', 'ports': [{'name': 'http', 'port': 80, 'protocol': 'TCP', 'host_port': null}], 'replicas': 1, 'env': <String, String>{},
                    'secrets': <Object>[], 'volumes': <Object>[], 'size': 'S', 'node': null, 'health': '/health', 'run_as': 1000, 'host_network': false},
                  'reach': {'kind': 'lan', 'ports': <Object>[]},
                  'isolation': {'internet': false, 'talks_to': <Object>[]},
                },
          'assumptions': roon ? ['host network for discovery, as Roon documents'] : ['port 80, the image\'s default'],
          'notes': ['namespace ${roon ? 'music' : 'sandbox'} is new'],
          'dryRun': roon
              ? {'summary': 'refused', 'risk': 'high', 'refusals': [{'code': 'HOST_NETWORK_NOT_ISOLATABLE', 'detail': 'no NetworkPolicy applies to a host-network pod'}, {'code': 'IMAGE_ARCH_UNSCHEDULABLE', 'detail': 'amd64 only; every schedulable node is arm64'}], 'files': <String, String>{}}
              : {'summary': 'deploy whoami into the new namespace sandbox', 'risk': 'low', 'refusals': <Object>[], 'files': whoamiFiles},
        });
      case '/api/ops/actions':
        return json({'id': 'ask_9', 'kind': body['kind'], 'status': 'proposed', 'target': body['target'], 'params': body['params'], 'reason': body['reason'], 'ticket': body['ticket'], 'path': 'pr'}, 201);
      case '/api/ops/asks/ask_9/approve':
        return json({
          'id': 'ask_9', 'kind': 'deploy_service', 'status': 'pr_opened', 'path': 'pr', 'target': {'kind': 'service', 'namespace': 'sandbox', 'name': 'whoami'},
          'pr': {'repo': 'lcoleman0422/quantlay-infra', 'number': 7, 'url': 'https://github.com/lcoleman0422/quantlay-infra/pull/7', 'head': 'console/deploy-whoami-chg-12', 'base': 'main', 'state': 'open'},
        });
    }
    return http.Response('no such route', 500);
  });
}

void main() {
  setUpAll(noRuntimeFonts);

  test('the draft becomes the blueprint the service checks, and a blueprint comes back as a draft', () {
    final DeployDraft d = DeployDraft()
      ..namespace = 'sandbox'
      ..name = 'whoami'
      ..image = ' traefik/whoami:v1.10 '
      ..lan = true
      ..node = 'spark1';
    d.ports.first
      ..port = 80
      ..hostPort = 80;
    d.talksTo.add(DraftTalk(namespace: 'ml', service: 'dagster-webserver', port: 80));
    expect(d.previewable, isTrue);
    expect(d.submittable, isFalse, reason: 'a reason and a CHG- ticket open the PR');
    d
      ..reason = 'try the paved road'
      ..ticket = 'chg-12';
    expect(d.submittable, isTrue);
    final Map<String, dynamic> bp = d.toBlueprint();
    expect(bp['namespace'], {'name': 'sandbox', 'create': true, 'tier': 'app'});
    expect((bp['service'] as Map)['image'], 'traefik/whoami:v1.10');
    expect((bp['service'] as Map)['ports'], [
      {'name': 'http', 'port': 80, 'protocol': 'TCP', 'host_port': 80},
    ]);
    expect(bp['reach'], {'kind': 'lan'});
    final DeployDraft back = DeployDraft.fromBlueprint(jsonDecode(jsonEncode(bp)) as Map<String, dynamic>);
    expect(jsonEncode(back.toBlueprint()), jsonEncode(bp));
    expect((DeployDraft()..namespace = 'Sandbox').namespaceValid, isFalse);
  });

  test('a console deploy follows its PR: awaiting merge, Flux reconciling, the rollout, then Ready', () {
    final DateTime t0 = DateTime.parse('2026-10-03T15:00:00Z');
    final DeployWatch w = DeployWatch.forPr(
      repo: 'lcoleman0422/quantlay-infra',
      number: 7,
      target: const DeployTarget(env: 'shared', namespace: 'quantlay', workload: 'quantlay-web', kustomization: 'quantlay-web'),
      seenAt: t0,
    );
    expect(w.viaPr, isTrue);
    expect(w.title, 'quantlay-web → quantlay');
    expect(w.phase, DeployPhase.merging);

    Estate estate({Map<String, dynamic>? kustomization, String status = 'OK'}) {
      final Map<String, dynamic> j = liveEstateJson();
      (j['delivery'] as Map<String, dynamic>)['kustomizations'] = [?kustomization];
      ((j['nodes'] as List).firstWhere((n) => (n as Map)['id'] == 'web') as Map<String, dynamic>)['status'] = status;
      return Estate.fromJson(j);
    }

    Map<String, dynamic> ks({required bool ready}) =>
        {'name': 'quantlay-web', 'namespace': 'flux-system', 'ready': ready, 'suspended': false, 'revision': 'main@sha1:9a1b2c3d', 'message': ready ? 'Applied revision' : 'reconciliation in progress', 'path': './apps/quantlay-web/overlays/shared'};

    // not merged: no Kustomization of its name yet
    w.advance(estate(), t0);
    expect(w.phase, DeployPhase.merging);
    expect(w.phase.label, 'Awaiting merge');
    // merged: Flux has it and is reconciling
    w.advance(estate(kustomization: ks(ready: false)), t0);
    expect(w.phase, DeployPhase.reconciling);
    // applied, the pods not Ready yet
    w.advance(estate(kustomization: ks(ready: true), status: 'DEGRADED'), t0);
    expect(w.phase, DeployPhase.rolling);
    expect(w.active, isTrue);
    // Ready
    w.advance(estate(kustomization: ks(ready: true)), t0.add(const Duration(minutes: 3)));
    expect(w.phase, DeployPhase.done);
    expect(w.note, 'Ready');
    expect(w.endedAt, t0.add(const Duration(minutes: 3)));
    expect(w.active, isFalse);
  });

  testWidgets('live: New → Deploy a service → Roon refused in words → whoami previewed file by file → one PR, followed', (tester) async {
    EstateData.current = Estate.fromJson(liveEstateJson());
    await pumpConsole(tester, const EstateApp());
    final ConsoleState state = stateOf(tester);
    final DeployOps ops = DeployOps();
    state.api = OpsApi('/api', client: ops.client);
    state.go(null);
    state.applyLive(Estate.fromJson(liveEstateJson()));
    await settle(tester);
    if (state.analystFor != null) state.closeAnalyst();
    await settle(tester);
    expect(state.writerEmail, 'owner@quantlay.world');

    // New → Deploy a service…: the sheet opens and reads what it offers.
    await tester.tap(find.widgetWithText(FilledButton, 'New'));
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('new:deploy')));
    await settle(tester);
    expect(state.deployOpen, isTrue);
    expect(find.byType(DeploySheet), findsOneWidget);
    expect(ops.requests.where((r) => r.url.path == '/api/ops/deploy/options'), hasLength(1));
    expect(state.deployOptions?.nodes.where((n) => n.schedulable).map((n) => n.name), ['spark1', 'spark3']);

    final Finder scroll = find.descendant(of: find.byType(DeploySheet), matching: find.byType(Scrollable)).first;
    Future<void> tapInSheet(Finder target) async {
      await tester.scrollUntilVisible(target, 120, scrollable: scroll);
      await tester.tap(target);
      await settle(tester);
    }

    Future<void> type(String hint, String value) async {
      await tester.scrollUntilVisible(field(hint), -120, scrollable: scroll);
      await tester.enterText(field(hint), value);
      await settle(tester);
    }

    // Roon, the reference: refused with its reason, and nothing to open.
    await type('lowercase, digits and -', 'sandbox');
    await type('whoami', 'roon');
    await type('traefik/whoami:v1.10 · ghcr.io/owner/app:tag', 'ghcr.io/roonlabs/roonserver:latest');
    await tapInSheet(find.widgetWithText(FilledButton, 'Preview'));
    await tester.scrollUntilVisible(find.byKey(const ValueKey('refusal:IMAGE_ARCH_UNSCHEDULABLE')), 120, scrollable: scroll);
    expect(find.text('CAN\'T DEPLOY THIS HERE'), findsOneWidget);
    expect(find.textContaining('every schedulable node is arm64', findRichText: true), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Open pull request'), findsNothing);
    expect(ops.requests.where((r) => r.url.path == '/api/ops/actions'), isEmpty, reason: 'a preview creates no ask');

    // whoami: every file of the PR, one on show; the reason and ticket keep the preview.
    await type('whoami', 'whoami');
    expect(state.deployPlan, isNull, reason: 'a change to the blueprint drops the preview');
    await type('traefik/whoami:v1.10 · ghcr.io/owner/app:tag', 'traefik/whoami:v1.10');
    await tapInSheet(find.widgetWithText(FilledButton, 'Preview'));
    final Map<String, dynamic> sent = (jsonDecode(ops.requests.lastWhere((r) => r.url.path == '/api/ops/deploy/preview').body) as Map).cast<String, dynamic>();
    expect(((sent['blueprint'] as Map)['service'] as Map)['image'], 'traefik/whoami:v1.10');
    expect((sent['blueprint'] as Map)['namespace'], {'name': 'sandbox', 'create': true, 'tier': 'app'});
    await tester.scrollUntilVisible(find.text('PREVIEW · RISK LOW · 9 FILES'), 120, scrollable: scroll);
    expect(state.deployPlan?.edited, containsAll(['platform/kustomization.yaml', 'platform/flux/gotk-sync.yaml', 'platform/home/30-lan-dns.yaml']));
    expect(state.deployPlan?.image, 'traefik/whoami@sha256:b2c3');
    await tester.scrollUntilVisible(find.byKey(const ValueKey('deploy-file:apps/whoami/base/whoami.yaml')), 120, scrollable: scroll);
    expect(find.text('A reason and a CHG- ticket open it.'), findsOneWidget);
    await tapInSheet(find.byKey(const ValueKey('deploy-file:apps/whoami/base/whoami.yaml')));
    expect(state.deployFile, 'apps/whoami/base/whoami.yaml');
    await tester.scrollUntilVisible(find.textContaining('name: whoami'), 120, scrollable: scroll);
    await type('why this, now', 'try the paved road');
    await type('CHG-', 'CHG-12');
    expect(state.deployPlan, isNotNull, reason: 'the reason and the ticket are not in the blueprint');

    // Open pull request: proposed as deploy_service, approved, PR #7 followed until it is merged.
    await tapInSheet(find.widgetWithText(FilledButton, 'Open pull request'));
    final Map<String, dynamic> proposed = (jsonDecode(ops.requests.singleWhere((r) => r.url.path == '/api/ops/actions').body) as Map).cast<String, dynamic>();
    expect(proposed['kind'], 'deploy_service');
    expect(proposed['target'], {'kind': 'service', 'namespace': 'sandbox', 'name': 'whoami'});
    expect(proposed['ticket'], 'CHG-12');
    expect(ops.requests.where((r) => r.url.path == '/api/ops/asks/ask_9/approve'), hasLength(1));
    expect(state.deployOpen, isFalse);
    expect(find.byType(DeploySheet), findsNothing);
    expect(find.text('PR #7 opened · deploy whoami into sandbox · merge it to deploy'), findsOneWidget);
    final DeployWatch w = state.activeDeploys.single;
    expect(w.viaPr, isTrue);
    expect(w.pr, 7);
    expect(w.phase, DeployPhase.merging);
    expect(w.title, 'whoami → sandbox');

    await unmount(tester);
  });

  testWidgets('live: "deploy …" in the composer drafts a blueprint card; Open in form fills the form; Roon\'s draft is refused in words', (tester) async {
    EstateData.current = Estate.fromJson(liveEstateJson());
    await pumpConsole(tester, const EstateApp());
    final ConsoleState state = stateOf(tester);
    final DeployOps ops = DeployOps();
    state.api = OpsApi('/api', client: ops.client);
    state.go(null);
    state.applyLive(Estate.fromJson(liveEstateJson()));
    await settle(tester);
    if (state.analystFor != null) state.closeAnalyst();
    state.openComposer();
    await settle(tester);

    Future<void> say(String words) async {
      await tester.enterText(field('e.g. allow 443 from branch-b to the app subnet'), words);
      await tester.tap(find.widgetWithText(FilledButton, 'Send'));
      await settle(tester);
    }

    // whoami: the card says what, where and what was assumed; no ask is made
    await say('deploy whoami on the house network so my phone can reach it');
    expect((jsonDecode(ops.requests.singleWhere((r) => r.url.path == '/api/ops/drafts/deploy').body) as Map)['text'], 'deploy whoami on the house network so my phone can reach it');
    expect(find.byKey(const ValueKey('chat-draft:sandbox/whoami')), findsOneWidget);
    expect(find.text('DEPLOY sandbox/whoami · NEW NAMESPACE'), findsOneWidget);
    expect(find.text('http://whoami.home on the house LAN'), findsOneWidget);
    expect(find.text('· port 80, the image\'s default'), findsOneWidget);
    expect(find.textContaining('9 files · risk low'), findsOneWidget);
    expect(ops.requests.where((r) => r.url.path == '/api/ops/actions'), isEmpty);

    // Open in form: the composer gives way to the form, filled with the draft
    await tester.tap(find.descendant(of: find.byKey(const ValueKey('chat-draft:sandbox/whoami')), matching: find.widgetWithText(FilledButton, 'Open in form')));
    await settle(tester);
    expect(state.composer, isFalse);
    expect(state.deployOpen, isTrue);
    final DeployDraft d = state.deployDraft;
    expect([d.namespace, d.name, d.image, d.lan, d.newNamespace, d.health], ['sandbox', 'whoami', 'traefik/whoami:v1.10', true, true, '/health']);
    expect(d.ports.single.port, 80);
    expect(find.widgetWithText(TextField, 'whoami'), findsWidgets);
    state.closeDeployForm();
    await settle(tester);

    // Roon: drafted with the host network it needs, and refused in words; the form carries both
    state.openComposer();
    await settle(tester);
    await say('install roon server for streaming to the house');
    expect(find.text('CAN\'T DEPLOY THIS HERE'), findsOneWidget);
    expect(find.textContaining('host network not isolatable · '), findsOneWidget);
    expect(find.textContaining('image arch unschedulable · '), findsOneWidget);
    await tester.tap(find.descendant(of: find.byKey(const ValueKey('chat-draft:music/roon')), matching: find.widgetWithText(FilledButton, 'Open in form')));
    await settle(tester);
    expect(state.deployDraft.hostNetwork, isTrue);
    expect(state.deployDraft.toBlueprint()['service'], containsPair('host_network', true));
    expect(state.deployDraft.env, {'TZ': 'America/New_York'});
    expect(state.deployDraft.volumes.single.mountPath, '/Roon');

    await unmount(tester);
  });
}
