import 'dart:convert';

import 'package:estate_dashboard/console/console_state.dart';
import 'package:estate_dashboard/console/model/estate_data.dart';
import 'package:estate_dashboard/console/model/live_estate.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'helpers.dart';

/// The ops service as a `MockClient`: every route the console calls, answered from the fixtures
/// in helpers.dart; the last request is kept so a test can read what the console sent.
class FakeOps {
  FakeOps({this.writer = true, this.signedIn = true});
  final bool writer;
  final bool signedIn;
  http.Request? last;
  final List<http.Request> requests = [];

  http.Response _json(Object body, [int status = 200]) => http.Response(jsonEncode(body), status, headers: const {'content-type': 'application/json'});

  late final MockClient client = MockClient((request) async {
    last = request;
    requests.add(request);
    final String path = request.url.path;
    final Map<String, String> q = request.url.queryParameters;
    if (request.method == 'POST' && !signedIn) return _json({'refusal': 'ACCESS_JWT_MISSING', 'detail': 'no Cf-Access-Jwt-Assertion header'}, 401);
    switch (path) {
      case '/api/estate':
        return _json(liveEstateJson());
      case '/api/whoami':
        return _json(writer ? {'email': 'owner@quantlay.world', 'via': 'cloudflare-access', 'writer': true} : {'email': null, 'writer': false, 'why': 'ACCESS_JWT_MISSING'});
      case '/api/k8s/workload':
        if (q['name'] != 'quantlay-web') return _json({'error': 'not_found', 'detail': '${q['kind']} ${q['ns']}/${q['name']} is not in the latest snapshot'}, 404);
        return _json(workloadJson());
      case '/api/k8s/logs':
        if (q['pod'] == 'gone') return _json({'refusal': 'K8S_API', 'reference': 'pods/gone/log', 'detail': 'HTTP 404'}, 404);
        return _json({'namespace': q['ns'], 'pod': q['pod'], 'container': q['container'], 'previous': q['previous'] == '1', 'timestamps': q['timestamps'] == '1', 'tailLines': int.parse(q['tailLines']!), 'bytes': 61, 'truncated': false, 'at': 1759396000.5, 'log': '2026-10-02T09:15:01Z GET /health 200\nWARN upstream slow 812 ms\npanic: no\n'});
      case '/api/k8s/events':
        return _json({'namespace': q['ns'], 'count': 1, 'items': [eventJson()]});
      case '/api/ops/actions':
        final Map<String, dynamic> body = jsonDecode(request.body) as Map<String, dynamic>;
        if (body['ticket'] == 'CHG-0') return _json({'error': 'bad_request', 'detail': 'ticket must match ^CHG-\\d+\$'}, 400);
        if ((body['target'] as Map)['namespace'] == 'kube-system') return _json({'refusal': 'TARGET_NOT_MANAGED', 'reference': 'kube-system/coredns', 'detail': 'managed namespaces: quantlay, quantlay-lab, llm'}, 403);
        return _json(askJson(kind: body['kind'].toString(), params: (body['params'] as Map).cast<String, dynamic>(), reason: body['reason'].toString(), ticket: body['ticket'].toString()), 201);
      case '/api/ops/asks/ask_1/approve':
        return _json(askJson(status: 'executed', receipt: {'executedAt': '2026-10-02T09:16:00Z', 'by': 'estate-operator', 'approver': 'owner@quantlay.world', 'askId': 'ask_1', 'calls': [{'method': 'PATCH', 'path': '/apis/apps/v1/namespaces/quantlay/deployments/quantlay-web', 'status': 200}], 'observed': {'generation': 13}}));
      case '/api/ops/asks/ask_1/reject':
        return _json(askJson(status: 'rejected', error: (jsonDecode(request.body) as Map)['reason']?.toString()));
      case '/api/ops/asks':
        return _json({'asks': [askJson()]});
      case '/api/ops/audit':
        return _json({'rows': [auditJson(seq: 2, at: 1759396000, kind: 'action.executed', summary: 'restart executed'), auditJson(seq: 1, at: 1759395900, kind: 'action.proposed', summary: 'restart proposed: cells stuck (CHG-7)')]});
      case '/api/delivery':
        return _json(liveEstateJson()['delivery'] as Map<String, dynamic>);
      case '/api/delivery/pr/quantlay/quantlay-infra/12/diff':
        return _json({'repo': 'quantlay/quantlay-infra', 'number': 12, 'diff': 'diff --git a/k8s/quantlay/web.yaml b/k8s/quantlay/web.yaml\n--- a/k8s/quantlay/web.yaml\n+++ b/k8s/quantlay/web.yaml\n@@ -7,4 +7,4 @@ spec:\n   selector:\n-  replicas: 2\n+  replicas: 3\n   template:\n'});
      case '/api/delivery/promote':
        return _json({'repo': 'quantlay/quantlay-infra', 'number': 13, 'url': 'https://github.com/quantlay/quantlay-infra/pull/13'}, 201);
    }
    return http.Response('no such route', 500);
  });
}

void main() {
  group('OpsApi', () {
    test('reads a workload into the typed detail: pods worst first, revisions, events', () async {
      final FakeOps ops = FakeOps();
      final OpsApi api = OpsApi('/api', client: ops.client);
      final WorkloadDetail d = WorkloadDetail.fromJson(await api.workload('quantlay', 'quantlay-web', 'deployment'));
      expect(ops.last!.url.queryParameters, {'ns': 'quantlay', 'name': 'quantlay-web', 'kind': 'deployment'});
      expect(d.ref, 'quantlay/quantlay-web');
      expect(d.wanted, 2);
      expect(d.ready, 1);
      expect(d.revision, 12);
      expect(d.pods, hasLength(2));
      expect(d.pods.first.name, 'quantlay-web-7d9f8b6c4-x2k9z');
      expect(d.pods.first.bad, isTrue);
      expect(d.pods.first.lastReason, 'CrashLoopBackOff');
      expect(d.pods.first.readyWords, '0/1');
      expect(d.pods.first.containers.single.state?.words, 'waiting · CrashLoopBackOff');
      expect(d.pods.last.cpu, '12m');
      expect(d.pods.last.mem, '48 MB');
      expect(d.pods.last.age, '1d 3h');
      expect(d.pods.last.containerNames, ['nginx', 'init-config']);
      expect(d.notReady, 1);
      expect(d.restarts, 3);
      expect(d.fleetLine, '2 pods · 1 not ready · 3 restarts');
      expect(d.earlierRevisions.map((r) => r.revision), [11]);
      expect(d.earlierRevisions.single.words, 'rev 11 · web@813c4046');
      expect(d.events.first.warning, isTrue);
      expect(d.events.first.line, startsWith(clockWords('2026-10-02T09:14:50Z')));
      expect(d.events.first.line, contains('BackOff · Back-off restarting failed container (×3)'));
      expect(d.images.single.pinned, isTrue);
      expect(d.endpoints.single.notReady, ['10.42.0.9']);
      expect(d.pvcs, isEmpty);
    });

    test('reads a log with its flags and counts its bytes', () async {
      final FakeOps ops = FakeOps();
      final OpsApi api = OpsApi('/api', client: ops.client);
      final Map<String, dynamic> out = await api.logs('quantlay', 'quantlay-web-7d9f8b6c4-x2k9z', container: 'nginx', tailLines: 500, previous: true);
      expect(ops.last!.url.queryParameters, {'ns': 'quantlay', 'pod': 'quantlay-web-7d9f8b6c4-x2k9z', 'container': 'nginx', 'tailLines': '500', 'previous': '1', 'timestamps': '0'});
      expect(out['previous'], isTrue);
      expect((out['log'] as String).split('\n').where((l) => l.isNotEmpty), hasLength(3));
      // A missing pod is a refusal with the service's reference and detail, not a crash.
      await expectLater(api.logs('quantlay', 'gone'), throwsA(isA<OpsRefusal>().having((e) => e.code, 'code', 'K8S_API').having((e) => e.status, 'status', 404).having((e) => e.reference, 'reference', 'pods/gone/log').having((e) => e.words, 'words', 'K8S_API · HTTP 404')));
    });

    test('proposes an action and parses the ask with its dry run; approving yields the receipt', () async {
      final FakeOps ops = FakeOps();
      final OpsApi api = OpsApi('/api', client: ops.client);
      final Ask ask = Ask.fromJson(await api.proposeAction({
        'kind': 'restart',
        'target': {'kind': 'deployment', 'namespace': 'quantlay', 'name': 'quantlay-web'},
        'params': <String, dynamic>{},
        'reason': 'cells stuck',
        'ticket': 'CHG-7',
      }));
      expect(ops.last!.method, 'POST');
      expect(ops.last!.headers['content-type'], startsWith('application/json'));
      expect(jsonDecode(ops.last!.body), containsPair('ticket', 'CHG-7'));
      expect(ask.id, 'ask_1');
      expect(ask.pending, isTrue);
      expect(ask.kind, 'restart');
      expect(ask.path, 'operator');
      expect(ask.target?.name, 'quantlay-web');
      expect(ask.actorEmail, 'owner@quantlay.world');
      expect(ask.who, 'console');
      expect(ask.request, 'Restart quantlay/quantlay-web');
      expect(ask.why, 'cells stuck · CHG-7');
      expect(ask.dryRun?.summary, 'rolling restart of 2 pods of quantlay/quantlay-web (RollingUpdate, maxSurge 25%, maxUnavailable 25%)');
      expect(ask.dryRun?.risk, 'low');
      expect(ask.dryRun?.lines, hasLength(2));
      expect(ask.dryRun?.expectedMinutes, 2);
      expect(ask.decidedWords, isNull);

      final Ask done = Ask.fromJson(await api.approveAsk('ask_1'));
      expect(done.executed, isTrue);
      expect(done.receipt?.observedWords, 'generation 13');
      expect(done.receipt?.calls.single['method'], 'PATCH');
      expect(done.decidedWords, 'Restarted · generation 13 · by owner@quantlay.world');

      final Ask no = Ask.fromJson(await api.rejectAsk('ask_1', 'not now'));
      expect(no.status, 'rejected');
      expect(no.decidedWords, 'Rejected · not now');
      expect(jsonDecode(ops.last!.body), {'reason': 'not now'});
    });

    test('maps every failure to an OpsRefusal: 401 Access, 400 bad_request, 403 refusal, 404, 503, non-JSON', () async {
      final FakeOps out = FakeOps(signedIn: false);
      final OpsApi api = OpsApi('/api', client: out.client);
      await expectLater(
        api.proposeAction({'kind': 'restart'}),
        throwsA(isA<OpsRefusal>().having((e) => e.notSignedIn, 'notSignedIn', isTrue).having((e) => e.code, 'code', 'ACCESS_JWT_MISSING').having((e) => e.words, 'words', 'Sign in through Cloudflare Access to act').having((e) => e.toString(), 'toString', 'Bad state: Sign in through Cloudflare Access to act')),
      );
      // A StateError, so the existing catch sites keep working.
      await expectLater(api.approveAsk('ask_1'), throwsA(isA<StateError>()));

      final FakeOps ops = FakeOps();
      final OpsApi ok = OpsApi('/api', client: ops.client);
      await expectLater(
        ok.proposeAction({'kind': 'restart', 'target': {'namespace': 'quantlay'}, 'ticket': 'CHG-0'}),
        throwsA(isA<OpsRefusal>().having((e) => e.code, 'code', 'bad_request').having((e) => e.status, 'status', 400).having((e) => e.words, 'words', contains('ticket must match'))),
      );
      await expectLater(
        ok.proposeAction({'kind': 'restart', 'target': {'namespace': 'kube-system', 'name': 'coredns'}, 'ticket': 'CHG-1'}),
        throwsA(isA<OpsRefusal>().having((e) => e.code, 'code', 'TARGET_NOT_MANAGED').having((e) => e.notSignedIn, 'notSignedIn', isFalse).having((e) => e.words, 'words', 'TARGET_NOT_MANAGED · managed namespaces: quantlay, quantlay-lab, llm')),
      );
      await expectLater(ok.workload('quantlay', 'absent', 'deployment'), throwsA(isA<OpsRefusal>().having((e) => e.code, 'code', 'not_found').having((e) => e.status, 'status', 404)));
      await expectLater(ok.promote(repo: 'x'), isA<Future<Map<String, dynamic>>>());
      await expectLater(OpsApi('/api', client: MockClient((_) async => http.Response('', 503))).asks(), throwsA(isA<OpsRefusal>().having((e) => e.words, 'words', 'HTTP 503')));
      await expectLater(OpsApi('/api', client: MockClient((_) async => http.Response('<html>', 502))).whoami(), throwsA(isA<OpsRefusal>().having((e) => e.words, 'words', 'HTTP 502')));
    });

    test('whoami, asks, audit, delivery, the PR diff and promote hit their routes', () async {
      final FakeOps ops = FakeOps(writer: false);
      final OpsApi api = OpsApi('/api', client: ops.client);
      expect((await api.whoami())['writer'], isFalse);
      expect((await api.asks(status: 'proposed'))['asks'], hasLength(1));
      expect(ops.last!.url.queryParameters, {'status': 'proposed', 'limit': '50'});
      final List<AuditRow> rows = [for (final r in (await api.audit(limit: 2, workload: 'quantlay/quantlay-web'))['rows'] as List) AuditRow.fromJson(r as Map<String, dynamic>)];
      expect(ops.last!.url.queryParameters, {'limit': '2', 'workload': 'quantlay/quantlay-web'});
      expect(rows.first.line, '${clockWords(1759396000)} owner@quantlay.world · restart executed');
      expect((await api.delivery())['prs'], hasLength(1));
      expect((await api.prDiff('quantlay/quantlay-infra', 12))['diff'], contains('+  replicas: 3'));
      expect(ops.last!.url.path, '/api/delivery/pr/quantlay/quantlay-infra/12/diff');
      expect((await api.promote())['number'], 13);
      expect(jsonDecode(ops.last!.body), <String, dynamic>{});
      await api.promote(repo: 'quantlay/quantlay-infra', head: 'development', base: 'main');
      expect(jsonDecode(ops.last!.body), {'repo': 'quantlay/quantlay-infra', 'head': 'development', 'base': 'main'});
    });
  });

  group('LiveEstate and ConsoleState over the service', () {
    test('a poll through the client swaps the estate in', () async {
      final FakeOps ops = FakeOps();
      Estate? got;
      final LiveEstate live = LiveEstate('/api', client: ops.client, onEstate: (e) => got = e);
      await live.poll();
      expect(got?.isFixture, isFalse);
      expect(live.ticks, 1);
      expect(live.lastError, isNull);
      expect(live.connected, isTrue);
    });

    test('the state follows the selection: whoami once, the workload detail, the audit lines, logs', () async {
      final FakeOps ops = FakeOps();
      final ConsoleState state = ConsoleState(reducedMotion: true);
      addTearDown(state.dispose);
      addTearDown(() => EstateData.current = Estate.fixtures);
      state.api = OpsApi('/api', client: ops.client);
      state.applyLive(Estate.fromJson(liveEstateJson()));
      await pumpEventQueue(times: 50);
      expect(state.isLive, isTrue);
      expect(state.writerEmail, 'owner@quantlay.world');
      // The first node (the edge) has no workload: nothing read, no actions.
      expect(state.sel, 'edge');
      expect(state.detail, isNull);
      expect(state.actionKinds, isEmpty);
      expect(ops.requests.where((r) => r.url.path == '/api/k8s/workload'), isEmpty);

      // Select the web cell: the detail and the audit arrive after the 200 ms debounce.
      state.select('web');
      expect(state.detail, isNull);
      await Future<void>.delayed(const Duration(milliseconds: 260));
      await pumpEventQueue(times: 50);
      expect(state.detail?.fleetLine, '2 pods · 1 not ready · 3 restarts');
      expect(state.auditRows.map((r) => r.summary), ['restart executed', 'restart proposed: cells stuck (CHG-7)']);
      expect(state.actionKinds, ['restart']);
      expect(state.currentReplicas, 2);

      // The next poll refreshes the detail while selected, and whoami is read only once.
      final int before = ops.requests.where((r) => r.url.path == '/api/k8s/workload').length;
      state.applyLive(Estate.fromJson(liveEstateJson()));
      await pumpEventQueue(times: 50);
      expect(ops.requests.where((r) => r.url.path == '/api/k8s/workload').length, before + 1);
      expect(ops.requests.where((r) => r.url.path == '/api/whoami').length, 1);

      // Logs: the editor opens on the first (worst) pod and the node's own container.
      state.toggleLogs();
      await pumpEventQueue(times: 50);
      expect(state.logsPodName, 'quantlay-web-7d9f8b6c4-x2k9z');
      expect(state.logsContainerName, 'nginx');
      expect(state.logLines, hasLength(3));
      expect(state.logsBytes, 61);
      expect(state.logsError, isNull);
      state.setLogsTail(2000);
      state.setLogsPrevious(true);
      await pumpEventQueue(times: 50);
      final http.Request logs = ops.requests.lastWhere((r) => r.url.path == '/api/k8s/logs');
      expect(logs.url.queryParameters['tailLines'], '2000');
      expect(logs.url.queryParameters['previous'], '1');
      expect(logs.url.queryParameters['container'], 'nginx');

      // A dry run, then confirm: the receipt becomes the toast and the ask clears.
      state.pickAction('restart');
      expect(state.actionReady, isFalse);
      state.setActionReason('cells stuck');
      state.setTicket('chg-7');
      expect(state.ticketValid, isTrue);
      expect(state.actionReady, isTrue);
      await state.proposeAction();
      expect(state.pendingAsk?.dryRun?.summary, startsWith('rolling restart of 2 pods'));
      expect(jsonDecode(ops.last!.body), containsPair('ticket', 'CHG-7'));
      await state.approveAsk('ask_1');
      expect(state.toast, 'Restarted · generation 13 · by owner@quantlay.world');
      expect(state.pendingAsk, isNull);
      expect(state.pendingAction, isNull);
      expect(state.decidedAsks['ask_1']?.executed, isTrue);
      expect(state.decided['ask_1'], isTrue);

      // Cancel after a dry run rejects it quietly; a scale carries its replicas.
      state.pickAction('scale');
      expect(state.actionReplicas, 3);
      state.setActionReason('one more cell');
      state.setTicket('CHG-8');
      await state.proposeAction();
      expect(jsonDecode(ops.last!.body)['params'], {'replicas': 3});
      state.cancelAction();
      await pumpEventQueue(times: 50);
      final http.Request reject = ops.requests.lastWhere((r) => r.url.path == '/api/ops/asks/ask_1/reject');
      expect(jsonDecode(reject.body), {'reason': 'cancelled from the console'});
      expect(state.pendingAsk, isNull);
      expect(state.toast, 'Restarted · generation 13 · by owner@quantlay.world');
      state.toggleLogs();
      expect(state.logs, isFalse);
    });

    test('not signed in: no writer, and a proposal says so inline', () async {
      final FakeOps ops = FakeOps(writer: false, signedIn: false);
      final ConsoleState state = ConsoleState(reducedMotion: true);
      addTearDown(state.dispose);
      addTearDown(() => EstateData.current = Estate.fixtures);
      state.api = OpsApi('/api', client: ops.client);
      state.applyLive(Estate.fromJson(liveEstateJson()));
      await pumpEventQueue(times: 50);
      expect(state.writerEmail, isNull);
      expect(state.whoamiWhy, 'ACCESS_JWT_MISSING');
      state.select('web');
      state.pickAction('restart');
      state.setActionReason('cells stuck');
      state.setTicket('CHG-7');
      await state.proposeAction();
      expect(state.pendingAsk, isNull);
      expect(state.actionError, 'Sign in through Cloudflare Access to act');
    });
  });

  group('the typed delivery block', () {
    test('parses pull requests, Kustomizations, CI and the tray chip', () {
      final Estate e = Estate.fromJson(liveEstateJson());
      expect(e.prs, hasLength(1));
      final DeliveryPr pr = e.prs.single;
      expect(pr.id, 'quantlay-infra#12');
      expect(pr.meta, 'quantlay-infra#12 · console/scale-quantlay-web-chg-7 → main · by estate-console[bot] · opened by the console');
      expect(pr.stages.map((s) => s.name), ['PR', 'LAB', 'PROD']);
      expect(pr.statusWord, 'OPEN · AWAITING REVIEW');
      expect(pr.isPromotion, isFalse);
      expect(e.kustomizations.single.deploying, isTrue);
      expect(e.kustomizations.single.shortRevision, 'main@0b4c2e1');
      expect(e.ci.single.outcome, 'success');
      expect(e.deploying, isTrue);
    });
  });
}
