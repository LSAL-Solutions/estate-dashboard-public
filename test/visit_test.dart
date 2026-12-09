import 'dart:convert';

import 'package:estate_dashboard/console/console_state.dart';
import 'package:estate_dashboard/console/model/deploys.dart';
import 'package:estate_dashboard/console/model/estate_data.dart';
import 'package:estate_dashboard/console/visit/browser.dart' as browser;
import 'package:estate_dashboard/console/visit/visit_link.dart';
import 'package:estate_dashboard/console/visit/visit_tour.dart';
import 'package:estate_dashboard/console/panels/estate_panel.dart' show singular;
import 'package:estate_dashboard/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

ConsoleState stateOf(WidgetTester tester) => tester.widget<ConsoleScope2>(find.byType(ConsoleScope2)).notifier!;

/// The visitor's page at [url], with the live fixture estate in place of the service's.
Future<ConsoleState> pumpVisit(WidgetTester tester, String url, {Size size = const Size(1440, 900)}) async {
  browser.resetBrowser(Uri.parse(url));
  addTearDown(browser.resetBrowser);
  EstateData.current = Estate.fromJson(liveEstateJson());
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = 0.62;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(() => EstateData.current = Estate.fixtures);
  await tester.runAsync(() async {
    await tester.pumpWidget(const EstateApp());
    await GoogleFonts.pendingFonts();
  });
  await settle(tester, frames: 6);
  return stateOf(tester);
}

void main() {
  setUpAll(noRuntimeFonts);

  group('the visitor link', () {
    test('the route, the service, the token and embed come from the address', () {
      VisitLink l = VisitLink.parse(Uri.parse('https://resume.example/visit/#/estate?sel=web&token=t1'));
      expect((l.visitor, l.route, l.sel, l.token, l.embed, l.tour), (true, VisitRoute.estate, 'web', 't1', false, null));
      l = VisitLink.parse(Uri.parse('https://resume.example/visit/#/since'));
      expect((l.route, l.token), (VisitRoute.since, null));
      l = VisitLink.parse(Uri.parse('https://resume.example/visit/#token=t2'));
      expect((l.route, l.token), (null, 't2'));
      l = VisitLink.parse(Uri.parse('https://resume.example/visit/?embed=1&demo=tour#/estate&token=t3'));
      expect((l.embed, l.tour, l.route, l.token), (true, null, VisitRoute.estate, 't3'), reason: 'embed: the stage, no tour');
      expect(VisitLink.parse(Uri.parse('https://estate.quantlay.world/#/?sel=web')).visitor, isFalse);
      // the résumé serves it at /console/: the page's mark says what it is
      l = VisitLink.parse(Uri.parse('https://resume.example/console/?embed=1#/estate?sel=web'), marked: true);
      expect((l.visitor, l.embed, l.route, l.sel, l.token), (true, true, VisitRoute.estate, 'web', null));
      expect(VisitLink.parse(Uri.parse('https://resume.example/console/#/estate')).visitor, isFalse);
      expect(VisitLink.withoutToken('/estate?sel=web&token=t1'), '/estate?sel=web');
      expect(VisitLink.withoutToken('token=t1'), '');
      expect(VisitLink.withoutToken('/since&token=t1'), '/since');
    });

    test('the tour’s entry keeps a way back only to the résumé', () {
      TourEntry t = VisitLink.parse(Uri.parse('https://resume.example/visit/?demo=tour&from=resume&return=http%3A%2F%2Flocalhost%3A3000%2Fprojects&step=deploy')).tour!;
      expect((t.fromWords, t.back.toString(), t.step), ('the résumé', 'http://localhost:3000/projects', 'deploy'));
      t = VisitLink.parse(Uri.parse('https://resume.example/visit/?demo=tour&from=resume&return=https%3A%2F%2Fresume.example%2F')).tour!;
      expect(t.back.toString(), 'https://resume.example/', reason: 'the page’s own origin');
      t = VisitLink.parse(Uri.parse('https://resume.example/visit/?demo=tour&return=https%3A%2F%2Fevil.example%2F')).tour!;
      expect((t.back, t.fromWords), (null, null), reason: 'never an open redirect');
      expect(VisitLink.parse(Uri.parse('https://resume.example/visit/?demo=other')).tour, isNull);
    });
  });

  group('the visitor’s reads', () {
    late List<http.Request> requests;
    late int status;
    late Map<String, dynamic> answer;

    ConsoleState connected() {
      requests = [];
      status = 200;
      answer = liveEstateJson();
      final MockClient client = MockClient((r) async {
        requests.add(r);
        if (r.url.path == '/visit/api/estate') return http.Response(jsonEncode(answer), status, headers: const {'content-type': 'application/json'});
        return http.Response('{"error": "no such visitor route"}', 404);
      });
      final ConsoleState s = ConsoleState()..connectVisitor('/visit/api', client: client);
      addTearDown(() {
        s.dispose();
        EstateData.current = Estate.fixtures;
      });
      return s;
    }

    test('every read carries the visitor’s token; a refused token ends the visit until a fresh one arrives', () async {
      final ConsoleState s = connected();
      expect((s.visitor, s.briefing), (true, false));
      expect(s.live!.started, isFalse, reason: 'no read before the token');
      s.applyVisit(VisitLink.parse(Uri.parse('https://resume.example/visit/#/estate&token=t1')));
      await pumpEventQueue();
      final http.Request read = requests.lastWhere((r) => r.url.path == '/visit/api/estate');
      expect(read.headers['Authorization'], 'Bearer t1');
      expect(s.isLive, isTrue);

      status = 401;
      answer = {'refusal': 'VISITOR_TOKEN_EXPIRED'};
      await s.live!.poll();
      expect(s.visitEnded, isTrue);
      expect(s.liveError, 'HTTP 401 · VISITOR_TOKEN_EXPIRED');

      status = 200;
      answer = liveEstateJson();
      s.applyVisit(VisitLink.parse(Uri.parse('https://resume.example/visit/#/estate&token=t2')));
      expect(s.visitEnded, isFalse);
      await pumpEventQueue();
      expect(requests.last.headers['Authorization'], 'Bearer t2');
      expect(requests.where((r) => r.url.path.contains('/ops/') || r.url.path.contains('/work')), isEmpty, reason: 'a visitor asks for no audit and no board');
    });

    test('a replayed deploy is the tour’s to move: the estate never advances it', () {
      final ConsoleState s = connected();
      EstateData.current = Estate.fromJson(liveEstateJson());
      s.startReplay();
      final DeployWatch w = s.replay!;
      expect((w.replay, w.phase, s.activeDeploys.contains(w)), (true, DeployPhase.queued, true));
      w.advance(EstateData.current, DateTime.now());
      expect(w.phase, DeployPhase.queued);
      s.endTour();
      expect((s.replay, s.deploys.containsKey('replay')), (null, false));
    });
  });

  group('the visitor’s page', () {
    testWidgets('read-only: no navigation, no New, no actions, no logs, no analyst; the token leaves the address bar', (tester) async {
      final ConsoleState state = await pumpVisit(tester, 'https://resume.example/visit/#/estate?sel=quantlay-web&token=secret-t');
      expect(state.visitor, isTrue);
      expect(browser.currentUri().fragment, '/estate?sel=quantlay-web', reason: 'the token is read, then dropped from the address');
      expect(find.text('Leo’s estate · live'), findsOneWidget);
      expect(find.text('VISITOR · READ-ONLY'), findsOneWidget);
      expect(find.byType(NavigationRail), findsNothing);
      expect(find.text('New'), findsNothing);
      expect(find.text('Work'), findsNothing);

      state.select(state.tourService!);
      await settle(tester);
      expect(find.text('READ-ONLY · A VISITOR’S VIEW'), findsOneWidget);
      expect(find.text('Logs'), findsNothing);
      expect(find.text('Look into it'), findsNothing);
      expect(find.text('ASK THE ESTATE'), findsNothing);
      await unmount(tester);
    });

    testWidgets('the résumé moves the fragment: the map, a service’s sheet, the briefing — no reload', (tester) async {
      final ConsoleState state = await pumpVisit(tester, 'https://resume.example/visit/#/estate&token=t1');
      final String svc = state.tourService!;
      browser.moveFragment('/since');
      await settle(tester);
      expect(state.briefing, isTrue);
      browser.moveFragment('/estate?sel=$svc');
      await settle(tester);
      expect((state.briefing, state.sel, state.nodePane, state.paneOpen), (false, svc, true, true));
      browser.moveFragment('/estate');
      await settle(tester);
      expect(state.nodePane, isFalse);
      await unmount(tester);
    });

    testWidgets('the tour: six steps over the real page, the replay on the map, ←/→/Esc, and back to the résumé', (tester) async {
      final ConsoleState state = await pumpVisit(tester,
          'https://resume.example/visit/?demo=tour&from=resume&return=https%3A%2F%2Fresume.example%2Fprojects#/estate&token=t1');
      expect(state.tourStep, isNull, reason: 'it starts when asked');
      await tester.tap(find.byKey(const ValueKey('visit-tour')));
      await settle(tester);
      expect(find.text('THE ESTATE · 1 OF ${tourSteps.length}'), findsOneWidget);
      expect(find.text('This is my estate, live'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await settle(tester);
      expect((state.tourStep, state.sel, state.nodePane), (1, state.tourService, true));

      await tester.tap(find.byKey(const ValueKey('tour-next')));
      await settle(tester);
      expect(state.briefing, isTrue);

      await tester.tap(find.byKey(const ValueKey('tour-next')));
      await settle(tester);
      expect(state.replay?.target.workload, isNotNull);
      expect(find.text('REPLAY · NOTHING DEPLOYS'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 2700));
      await settle(tester);
      expect(state.replay!.phase, DeployPhase.building);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await settle(tester);
      expect((state.tourStep, state.replay), (2, null), reason: 'leaving the step stops the replay');
      await tester.tap(find.byKey(const ValueKey('tour-next')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('tour-next')));
      await settle(tester);
      expect(find.text('WHAT YOU CANNOT SEE · 5 OF ${tourSteps.length}'), findsOneWidget);
      expect(find.text('Read-only, by the API server'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('tour-next')));
      await settle(tester);
      expect(find.text('Keep exploring'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('tour-back-home')));
      await settle(tester);
      expect(browser.leftFor.toString(), 'https://resume.example/projects');

      await tester.tap(find.text('Keep exploring'));
      await settle(tester);
      expect(state.tourStep, isNull);
      await tester.tap(find.byKey(const ValueKey('visit-tour')));
      await settle(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle(tester);
      expect(state.tourStep, isNull);
      await unmount(tester);
    });

    testWidgets('a tour link with a step starts there; embed=1 is the stage: no header, no tour', (tester) async {
      ConsoleState state = await pumpVisit(tester, 'https://resume.example/visit/?demo=tour&from=resume&step=since#token=t1');
      expect((state.tourStep, state.briefing), (2, true));
      await unmount(tester);

      state = await pumpVisit(tester, 'https://resume.example/visit/?embed=1&demo=tour&step=since#/estate&token=t1');
      expect((state.embed, state.tourStep), (true, null));
      expect(find.text('Leo’s estate · live'), findsNothing);
      expect(find.byKey(const ValueKey('visit-tour')), findsNothing);
      await unmount(tester);
    });

    testWidgets('never the board’s fixtures to a visitor: reading, then why not', (tester) async {
      // the résumé's /console/, marked the way nginx marks it: visitor mode, though the path is not /visit/
      browser.resetBrowser(Uri.parse('https://resume.example/console/#/estate'));
      browser.markedVisitor = true;
      addTearDown(browser.resetBrowser);
      await pumpConsole(tester, const EstateApp());
      final ConsoleState state = stateOf(tester);
      expect((state.visitor, state.isLive), (true, false));
      expect(find.byType(NavigationRail), findsNothing);
      expect(find.text('New'), findsNothing);
      expect(find.text('Reading the estate…'), findsOneWidget);
      expect(find.text('THE ESTATE · FIXTURES'), findsNothing);
      state.liveError = 'HTTP 502';
      state.showToast('x');
      await settle(tester);
      expect(find.text('The estate isn’t answering right now.'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('#/since in the third person for a visitor: lately on the estate, open the map', (tester) async {
      final ConsoleState state = await pumpVisit(tester, 'https://resume.example/visit/#/since');
      expect(state.briefing, isTrue);
      expect(find.text('LATELY ON THE ESTATE'), findsOneWidget);
      expect(find.text('Open the map'), findsOneWidget);
      expect(find.text('Got it · open the console'), findsNothing);
      expect(find.text('1 · NEEDS YOU NOW'), findsNothing);
      expect(find.textContaining('store’s history'), findsNothing);
      expect(state.briefHeadline, anyOf('All quiet on the estate.', endsWith('on the estate right now.')));
      expect(state.briefHeadline.contains('you'), isFalse);
      await tester.tap(find.text('Open the map'));
      await settle(tester);
      expect(state.briefing, isFalse);
      await unmount(tester);
    });

    testWidgets('a visitor’s headline and its first section agree: the alerts it counts are the rows under it', (tester) async {
      final Map<String, dynamic> j = liveEstateJson();
      final Map<String, dynamic> node = (j['nodes'] as List).firstWhere((n) => n['workload'] != null) as Map<String, dynamic>;
      j['alerts'] = [{'node': node['id'], 'chip': 'DEGRADED · ${node['name'].toString().toUpperCase()}', 'sentence': '${node['name']} is degraded'}];
      browser.resetBrowser(Uri.parse('https://resume.example/visit/#/since'));
      addTearDown(browser.resetBrowser);
      await pumpConsole(tester, const EstateApp());
      final ConsoleState state = stateOf(tester);
      EstateData.current = Estate.fromJson(j);
      state.go('since-refresh');
      state.briefing = true;
      await settle(tester);
      expect(state.briefHeadline, '1 alert on the estate right now.');
      expect(state.needsRows.map((r) => r.title), [node['name']]);
      expect(find.text('${node['name']} is degraded'), findsOneWidget);
      expect(find.text('Nothing needs attention.'), findsNothing);
      await tester.tap(find.text('${node['name']} is degraded'));
      await settle(tester);
      expect((state.briefing, state.sel), (false, node['id']));
      await unmount(tester);
    });

    test('words: one container, one registry; a node the visitor could not read is never bad', () {
      expect([singular('Containers'), singular('Registries'), singular('Ingress'), singular('Gateway')], ['container', 'registry', 'ingress', 'gateway']);
      final Map<String, dynamic> j = liveEstateJson();
      (j['nodes'] as List).first['status'] = 'NOT READ';
      final ServiceNode n = Estate.fromJson(j).nodes.first;
      expect((n.statusKind, n.statusBad), ('unknown', false));
    });

    testWidgets('a phone: the header, the tour’s words at the foot', (tester) async {
      final ConsoleState state = await pumpVisit(tester, 'https://resume.example/visit/?demo=tour&from=resume#/estate&token=t1', size: const Size(390, 844));
      expect(tester.takeException(), isNull);
      expect(state.showAs, ShowAs.list, reason: 'on a phone the map would fit to width in a third of the screen');
      state.startTour();
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('This is my estate, live'), findsOneWidget);
      await unmount(tester);
    });
  });
}
