import 'package:estate_dashboard/console/console_state.dart';
import 'package:estate_dashboard/console/model/deploys.dart';
import 'package:estate_dashboard/console/model/estate_data.dart';
import 'package:estate_dashboard/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

/// The live estate with one quantlay pipeline: `web` pushed to main (prod), in the given state,
/// prod's Flux Ready, and quantlay-web on [image].
Map<String, dynamic> withRun({String status = 'in_progress', String? conclusion, String image = 'registry.local/quantlay-web@sha256:c675c2d8', bool fluxReady = true, int ready = 2}) {
  final Map<String, dynamic> j = liveEstateJson();
  final Map<String, dynamic> delivery = j['delivery'] as Map<String, dynamic>;
  delivery['ci'] = [
    {
      'repo': 'lcoleman0422/quantlay', 'id': 371299, 'name': 'web', 'title': 'Merge pull request #24', 'branch': 'main', 'event': 'push', 'status': status, 'conclusion': conclusion,
      'url': 'https://github.com/lcoleman0422/quantlay/actions/runs/371299', 'at': '2026-10-03T14:32:46Z', 'createdAt': '2026-10-03T14:32:24Z', 'startedAt': '2026-10-03T14:32:24Z', 'sha': '61b51c1aaaaa', 'actor': 'owner',
    },
    {'repo': 'lcoleman0422/quantlay', 'id': 371288, 'name': 'web', 'branch': 'development', 'event': 'pull_request', 'status': 'completed', 'conclusion': 'success', 'at': '2026-10-03T14:31:00Z', 'sha': '6a1c28daaaaa'},
  ];
  delivery['kustomizations'] = [
    {'name': 'quantlay-prod', 'namespace': 'flux-system', 'ready': fluxReady, 'suspended': false, 'revision': 'main@sha1:30d81605', 'attempted': 'main@sha1:30d81605', 'message': fluxReady ? 'Applied revision' : 'reconciliation in progress', 'path': './clusters/prod'},
  ];
  final Map<String, dynamic> web = (j['platformServices'] as List).first as Map<String, dynamic>;
  web['image'] = image;
  web['ready'] = ready;
  return j;
}

void main() {
  setUpAll(noRuntimeFonts);

  test('a pipeline deploys where its branch says; pull-request checks and builds that ship nothing do not', () {
    CiRun run(String name, String branch, {String event = 'push', String repo = 'o/quantlay'}) => CiRun(repo: repo, name: name, branch: branch, event: event);
    expect(DeployTarget.of(run('web', 'main'))!.namespace, 'quantlay');
    expect(DeployTarget.of(run('web', 'development'))!.namespace, 'quantlay-lab');
    expect(DeployTarget.of(run('data', 'main'))!.workload, 'quantlay-data');
    expect(DeployTarget.of(run('sources', 'main'))!.where, 'datalake');
    expect(DeployTarget.of(run('sources', 'development')), isNull);
    expect(DeployTarget.of(run('web', 'development', event: 'pull_request')), isNull);
    expect(DeployTarget.of(run('web', 'feature/x')), isNull);
    expect(DeployTarget.of(run('test', 'development', repo: 'o/quantlay-agent')), isNull);
  });

  test('the other apps’ pipelines deploy too: Axis Learning by branch, the console from main, ops from development', () {
    CiRun run(String repo, String name, String branch, {String event = 'push'}) => CiRun(repo: 'lcoleman0422/$repo', name: name, branch: branch, event: event);
    final DeployTarget axisProd = DeployTarget.of(run('axis-study', 'axis', 'main'))!;
    expect((axisProd.env, axisProd.namespace, axisProd.workload, axisProd.kustomization), ('prod', 'axis-learning', 'axis-web', 'axis-web-prod'));
    final DeployTarget axisLab = DeployTarget.of(run('axis-study', 'axis', 'development'))!;
    expect((axisLab.env, axisLab.namespace, axisLab.kustomization), ('lab', 'axis-learning-lab', 'axis-web-lab'));
    expect(DeployTarget.of(run('axis-study', 'axis', 'development', event: 'pull_request')), isNull);
    expect(DeployTarget.of(run('axis-study', 'axis', 'claude/some-branch')), isNull);
    final DeployTarget console = DeployTarget.of(run('estate-dashboard', 'console', 'main'))!;
    expect((console.where, console.workload, console.kustomization), ('quantlay-ops', 'estate-console', 'platform'));
    expect(DeployTarget.of(run('estate-dashboard', 'console', 'development')), isNull);
    final DeployTarget ops = DeployTarget.of(run('quantlay-agent', 'ops', 'development'))!;
    expect((ops.where, ops.workload, ops.kustomization), ('quantlay-ops', 'quantlay-ops', 'platform'));
    expect(DeployTarget.of(run('quantlay-agent', 'ops', 'main')), isNull);
    expect(DeployTarget.of(run('quantmodel', 'ci', 'main')), isNull); // a pipeline the console does not map yet
  });

  test('a CI step belongs to the stage its name says; a job log is cut to a step by its times', () {
    expect(DeployStage.ofStep('Set up job'), DeployStage.runner);
    expect(DeployStage.ofStep('Run actions/checkout@v4'), DeployStage.runner);
    expect(DeployStage.ofStep('Analyze'), DeployStage.merge);
    expect(DeployStage.ofStep('Tests (ratchet against ci/known-failing-tests.txt)'), DeployStage.merge);
    expect(DeployStage.ofStep('Build the site'), DeployStage.build);
    expect(DeployStage.ofStep('Image'), DeployStage.build);
    expect(DeployStage.ofStep('Promote to lab'), DeployStage.promote);
    expect(DeployStage.ofStep('Take the digest lab ran'), DeployStage.promote);
    const String log = '2026-10-03T14:32:50.1Z before\n2026-10-03T14:32:51.2Z ##[group]Run flutter analyze\n2026-10-03T14:33:08.9Z No issues found!\n2026-10-03T14:33:10.5Z next step\n';
    final RunStep analyze = RunStep(number: 4, name: 'Analyze', status: 'completed', startedAt: DateTime.parse('2026-10-03T14:32:51Z'), completedAt: DateTime.parse('2026-10-03T14:33:09Z'));
    expect(stepLines(log, analyze), ['2026-10-03T14:32:51.2Z ##[group]Run flutter analyze', '2026-10-03T14:33:08.9Z No issues found!']);
  });

  test('a deploy is followed from its pipeline to its rollout: building, reconciling, deployed on a new image; a failed run fails it', () {
    final DateTime t0 = DateTime(2026, 10, 3, 14, 33);
    Estate e(Map<String, dynamic> j) => Estate.fromJson(j);
    final Estate start = e(withRun());
    final DeployWatch w = DeployWatch(run: start.ci.first, target: DeployTarget.of(start.ci.first)!, seenAt: t0, imageAtStart: 'registry.local/quantlay-web@sha256:c675c2d8');
    w.advance(start, t0);
    expect(w.phase, DeployPhase.building);
    expect(w.title, 'web 61b51c1 → prod');
    w.advance(e(withRun(status: 'completed', conclusion: 'success')), t0.add(const Duration(seconds: 20)));
    expect(w.phase, DeployPhase.promoting);
    w.advance(e(withRun(status: 'completed', conclusion: 'success', fluxReady: false)), t0.add(const Duration(seconds: 60)));
    expect(w.phase, DeployPhase.reconciling);
    w.advance(e(withRun(status: 'completed', conclusion: 'success', image: 'registry.local/quantlay-web@sha256:47bafe31', ready: 1)), t0.add(const Duration(seconds: 90)));
    expect(w.phase, DeployPhase.rolling);
    w.advance(e(withRun(status: 'completed', conclusion: 'success', image: 'registry.local/quantlay-web@sha256:47bafe31')), t0.add(const Duration(seconds: 120)));
    expect(w.phase, DeployPhase.done);
    expect(w.active, isFalse);
    expect(w.note, 'rev 3 Ready');

    final DeployWatch bad = DeployWatch(run: start.ci.first, target: DeployTarget.of(start.ci.first)!, seenAt: t0);
    bad.advance(e(withRun(status: 'completed', conclusion: 'failure')), t0);
    expect(bad.phase, DeployPhase.failed);
    expect(bad.note, 'failure');

    // a CI that passed but rolled no new image (the tree did not change) is done after the settle time
    final DeployWatch same = DeployWatch(run: start.ci.first, target: DeployTarget.of(start.ci.first)!, seenAt: t0, imageAtStart: 'registry.local/quantlay-web@sha256:c675c2d8');
    same.advance(e(withRun(status: 'completed', conclusion: 'success')), t0);
    same.advance(e(withRun(status: 'completed', conclusion: 'success')), t0.add(DeployWatch.settle + const Duration(seconds: 1)));
    expect(same.phase, DeployPhase.done);
  });

  testWidgets('a deploy in flight is announced, shown on every page and on the map; when it lands it is announced again; with none, Delivery rests and lists the past ones', (tester) async {
    EstateData.current = Estate.fromJson(withRun());
    await pumpConsole(tester, const EstateApp());
    final ConsoleState state = tester.widget<ConsoleScope2>(find.byType(ConsoleScope2)).notifier!;
    state.go(null);
    state.closeAnalyst();
    state.applyLive(Estate.fromJson(withRun()));
    await settle(tester);

    // followed and announced, with a way to it
    expect(state.activeDeploys.single.title, 'web 61b51c1 → prod');
    expect(state.toast, 'Deploying web 61b51c1 → prod · building');
    expect(state.toastAction?.$1, 'View');
    // the top bar's chip, on the Estate page
    expect(find.textContaining('BUILDING · web 61b51c1 → prod'), findsOneWidget);
    // the map marks the workload it lands on
    expect(state.view, ConsoleView.estate);

    // the chip opens it on Delivery, live: no replay bar, the live strip instead
    await tester.tap(find.textContaining('BUILDING · web 61b51c1 → prod'));
    await settle(tester, frames: 6);
    expect(state.view, ConsoleView.delivery);
    expect(find.textContaining('Now · web 61b51c1 into quantlay'), findsOneWidget);
    expect(find.textContaining('LIVE · BUILDING'), findsOneWidget);
    expect(find.byTooltip('Play the deploy again'), findsNothing);

    // a stage opens its logs; this run's steps come from the service
    await tester.tap(find.byKey(const ValueKey('stage:reconcile')));
    await settle(tester);
    expect(find.textContaining('RECONCILE · LOGS'), findsOneWidget);
    await tester.tap(find.byTooltip('Close the logs'));
    await settle(tester);

    // it lands: a new image, Ready
    state.applyLive(Estate.fromJson(withRun(status: 'completed', conclusion: 'success', image: 'registry.local/quantlay-web@sha256:47bafe31')));
    await settle(tester);
    expect(state.toast, 'Deployed web 61b51c1 → prod · rev 3 Ready');
    expect(state.activeDeploys, isEmpty);

    // back to the list: nothing deploying, the past deploy to replay, the PR checks apart
    state.clearDeliveryRun();
    await settle(tester, frames: 6);
    expect(find.text('Nothing is deploying.'), findsOneWidget);
    expect(find.textContaining('PAST DEPLOYS · 1'), findsOneWidget);
    expect(find.textContaining('OTHER PIPELINES'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('past:lcoleman0422/quantlay#371299')));
    await settle(tester, frames: 6);
    expect(find.textContaining('Replay · web 61b51c1 into quantlay'), findsOneWidget);
    expect(find.byTooltip('Play the deploy again'), findsOneWidget);

    await unmount(tester);
  });
}
