import 'package:estate_dashboard/console/changes_tray.dart';
import 'package:estate_dashboard/console/console_state.dart';
import 'package:estate_dashboard/console/model/estate_data.dart';
import 'package:estate_dashboard/console/overlays/editors.dart';
import 'package:estate_dashboard/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  setUpAll(noRuntimeFonts);

  test('a unified diff parses into numbered rows', () {
    final List<DiffLine> lines = DiffLine.parse('diff --git a/k8s/quantlay/web.yaml b/k8s/quantlay/web.yaml\nindex 1..2 100644\n--- a/k8s/quantlay/web.yaml\n+++ b/k8s/quantlay/web.yaml\n@@ -7,4 +7,4 @@ spec:\n   selector:\n-  replicas: 2\n+  replicas: 3\n   template:\n');
    expect(lines.first.sign, 'file');
    expect(lines.first.text, 'k8s/quantlay/web.yaml');
    expect(lines[1].sign, 'hunk');
    expect(lines[2], isA<DiffLine>().having((l) => l.sign, 'sign', ' ').having((l) => l.oldNo, 'old', 7).having((l) => l.newNo, 'new', 7));
    expect(lines[3], isA<DiffLine>().having((l) => l.sign, 'sign', '-').having((l) => l.text, 'text', '  replicas: 2').having((l) => l.oldNo, 'old', 8).having((l) => l.newNo, 'new', isNull));
    expect(lines[4], isA<DiffLine>().having((l) => l.sign, 'sign', '+').having((l) => l.text, 'text', '  replicas: 3').having((l) => l.oldNo, 'old', isNull).having((l) => l.newNo, 'new', 8));
    expect(lines[5].oldNo, 9);
    expect(lines[5].newNo, 9);
    expect(DiffLine.counts(lines), '+1 −1');
  });

  testWidgets('live: the tray lists GitHub pull requests with their stages and links, and the chip says DEPLOYING', (tester) async {
    EstateData.current = Estate.fromJson(liveEstateJson());
    await pumpConsole(tester, const EstateApp());
    final ConsoleState state = tester.widget<ConsoleScope2>(find.byType(ConsoleScope2)).notifier!;
    state.go(null);
    await settle(tester);

    // The tray button counts the live pull requests in its badge and says DEPLOYING in its
    // tooltip while Flux reconciles.
    expect(state.trayLabel, 'CHANGES 1 · DEPLOYING');
    expect(find.byTooltip('CHANGES 1 · DEPLOYING'), findsOneWidget);
    expect(find.descendant(of: find.byType(Badge), matching: find.text('1')), findsWidgets);
    expect(state.deploying, isTrue);

    await tester.tap(find.byTooltip('CHANGES 1 · DEPLOYING'));
    await settle(tester);
    expect(find.text('CHANGES · PULL REQUESTS ON GITHUB · FLUX APPLIES ON MERGE'), findsOneWidget);
    expect(find.text('CHANGES · EVERY ONE IS A PULL REQUEST'), findsNothing);
    expect(find.text('PR #412'), findsNothing);

    // The card: title, repo#number, author, the console badge, the stages PR → LAB → PROD.
    expect(find.text('Scale the lab cell'), findsOneWidget);
    expect(find.text('quantlay-infra#12'), findsOneWidget);
    expect(find.text('BY CONSOLE'), findsOneWidget);
    expect(find.text('OPEN · AWAITING REVIEW'), findsOneWidget);
    expect(find.textContaining('by estate-console[bot]'), findsOneWidget);
    expect(find.text('ask ask_1'), findsOneWidget);
    for (final stage in ['PR', 'LAB', 'PROD']) {
      expect(find.text(stage), findsOneWidget);
    }
    expect(find.text('applied'), findsOneWidget);
    expect(find.text('waiting'), findsOneWidget);
    // The stage bars in the tray (the node strip above the map has bars of its own).
    expect(find.descendant(of: find.byType(ChangesTray), matching: find.byType(LinearProgressIndicator)), findsNWidgets(3));

    // Links replace the board's demo buttons; the promotion is a tray-level button.
    expect(find.text('View code'), findsOneWidget);
    expect(find.text('Open PR ↗'), findsOneWidget);
    expect(find.text('Review on GitHub ↗'), findsOneWidget);
    expect(find.text('Merge on GitHub ↗'), findsOneWidget);
    expect(find.text('Approve (demo reviewer)'), findsNothing);
    expect(find.textContaining('Merge → deploy'), findsNothing);
    expect(find.text('Promote development → main'), findsOneWidget);
    // Not signed in: the promotion waits.
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Promote development → main')).onPressed, isNull);
    expect(find.text('Sign in through Cloudflare Access to promote.'), findsOneWidget);

    // Flux and CI below the cards.
    expect(find.text('FLUX · 1 KUSTOMIZATION'), findsOneWidget);
    expect(find.text('flux-system/quantlay-prod · main@0b4c2e1'), findsOneWidget);
    expect(find.text('RECONCILING'), findsOneWidget);
    expect(find.text('quantlay-prod: reconciliation in progress'), findsOneWidget);
    expect(find.text('CI · LAST RUNS'), findsOneWidget);
    expect(find.text('quantlay-infra · build · development · abc1234def56'), findsOneWidget);
    expect(find.text('SUCCESS'), findsOneWidget);

    // Open PR ↗ opens the pull request in a new tab through the console's opener (url_launcher in
    // the app; captured here), and copies nothing.
    final List<MethodCall> clipboard = [];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      clipboard.add(call);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    final List<Uri> opened = [];
    state.openLink = (uri) async => opened.add(uri);
    await tester.tap(find.text('Open PR ↗'));
    await settle(tester);
    expect(opened, [Uri.parse('https://github.com/quantlay/quantlay-infra/pull/12')]);
    expect(clipboard.where((c) => c.method == 'Clipboard.setData'), isEmpty);
    await tester.tap(find.text('Review on GitHub ↗'));
    await settle(tester);
    expect(opened, hasLength(2));
    expect(opened.last.toString(), 'https://github.com/quantlay/quantlay-infra/pull/12');

    // The copy icon is the secondary affordance: the link goes to the clipboard and the toast says so.
    await tester.tap(find.byTooltip('Copy link'));
    await settle(tester);
    final MethodCall copied = clipboard.singleWhere((c) => c.method == 'Clipboard.setData');
    expect((copied.arguments as Map)['text'], 'https://github.com/quantlay/quantlay-infra/pull/12');
    expect(find.text('Copied the link · https://github.com/quantlay/quantlay-infra/pull/12'), findsOneWidget);
    expect(opened, hasLength(2));

    // View code shows the real diff once it is read.
    state.prDiffs['quantlay-infra#12'] = 'diff --git a/k8s/quantlay/web.yaml b/k8s/quantlay/web.yaml\n--- a/k8s/quantlay/web.yaml\n+++ b/k8s/quantlay/web.yaml\n@@ -7,4 +7,4 @@ spec:\n   selector:\n-  replicas: 2\n+  replicas: 3\n   template:\n';
    await tester.tap(find.text('View code'));
    await settle(tester);
    expect(find.text('k8s/quantlay/web.yaml'), findsOneWidget);
    expect(find.text('  replicas: 2'), findsOneWidget);
    expect(find.text('  replicas: 3'), findsOneWidget);
    expect(find.textContaining('1 file · +1 −1'), findsOneWidget);
    expect(find.text('Open in GitHub ↗'), findsOneWidget);
    await tester.tap(find.text('Open in GitHub ↗'));
    await settle(tester);
    expect(opened, hasLength(3));
    expect(opened.last.toString(), 'https://github.com/quantlay/quantlay-infra/pull/12');
    await tester.tap(find.text('Close'));
    await settle(tester);
    expect(state.codeForPr, isNull);

    await unmount(tester);
  });

  testWidgets('live: the brief\'s Needs you rows come from the service and open what they name', (tester) async {
    final Map<String, dynamic> j = liveEstateJson();
    (j['sinceYouLeft'] as Map<String, dynamic>)['needsYou'] = [
      {'title': 'Restart quantlay/quantlay-web', 'sub': 'cells stuck · CHG-7', 'who': 'CONSOLE', 'accentTitle': true, 'go': 'agents:watcher'},
      {'title': 'PR #12 · Scale the lab cell', 'sub': 'quantlay/quantlay-infra · estate-console[bot] · awaiting your review', 'who': 'GITHUB', 'go': 'tray'},
      {'title': 'Flux quantlay-prod not ready', 'sub': 'reconciliation in progress', 'who': 'FLUX', 'accentSub': true, 'go': 'tray'},
    ];
    (j['sinceYouLeft'] as Map<String, dynamic>)['changedByWho'] = [
      {'title': 'restart executed', 'sub': 'quantlay/quantlay-web · 2026-10-02T09:16:40+00:00', 'who': 'OWNER@QUANTLAY.WO', 'go': null},
    ];
    EstateData.current = Estate.fromJson(j);
    await pumpConsole(tester, const EstateApp());
    final ConsoleState state = tester.widget<ConsoleScope2>(find.byType(ConsoleScope2)).notifier!;
    expect(find.byTooltip('Since you left · 3 need you'), findsOneWidget);
    expect(find.textContaining('3 things need you'), findsOneWidget);
    expect(find.text('Restart quantlay/quantlay-web'), findsOneWidget);
    expect(find.text('Flux quantlay-prod not ready'), findsOneWidget);
    expect(find.text('restart executed'), findsOneWidget);

    // A GitHub row opens the tray; the ask row opens the Agents view on the watcher.
    await tester.tap(find.text('PR #12 · Scale the lab cell'));
    await settle(tester);
    expect(state.briefing, isFalse);
    expect(state.trayOpen, isTrue);
    expect(find.text('Scale the lab cell'), findsOneWidget);
    state.toggleBriefing();
    await settle(tester);
    await tester.tap(find.text('Restart quantlay/quantlay-web'));
    await settle(tester);
    expect(state.view, ConsoleView.agents);
    expect(state.asel, 'watcher');

    await unmount(tester);
  });
}
