import 'package:estate_dashboard/console/console_state.dart';
import 'package:estate_dashboard/console/live/glyph.dart';
import 'package:estate_dashboard/console/live/live_map.dart';
import 'package:estate_dashboard/console/model/estate_data.dart';
import 'package:estate_dashboard/main.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// The live estate with the web cell in the given status, none of its pods Ready yet.
Map<String, dynamic> withWeb(String status) {
  final Map<String, dynamic> j = liveEstateJson();
  final Map<String, dynamic> web = (j['nodes'] as List).firstWhere((n) => (n as Map)['id'] == 'web') as Map<String, dynamic>;
  web['status'] = status;
  web['instances'] = 0;
  web['pods'] = [
    {'name': 'quantlay-web-7d9f8b6c4-x2k9z', 'node': 'spark3', 'ready': false, 'restarts': 0},
  ];
  return j;
}

void main() {
  setUpAll(noRuntimeFonts);

  test('a deploy coming up is no failure; an arm that gave its node to the refit rests; DOWN still fails', () {
    ServiceNode web(String status) => Estate.fromJson(withWeb(status)).nodes.firstWhere((n) => n.id == 'web');
    expect(web('STARTING').statusKind, 'starting');
    expect(glyphStatusOf(web('STARTING')), GlyphStatus.ok);
    expect(web('STARTING').statusBad, isFalse);
    expect(web('YIELDED').statusKind, 'yielded');
    expect(glyphStatusOf(web('YIELDED')), GlyphStatus.idle);
    expect(web('YIELDED').statusBad, isFalse);
    expect(glyphStatusOf(web('DOWN')), GlyphStatus.fail);
  });

  testWidgets('live: a model reading its weights wears the deploy halo, STARTING, not the failure shape', (tester) async {
    EstateData.current = Estate.fromJson(withWeb('STARTING'));
    await pumpConsole(tester, const EstateApp());
    final ConsoleState state = tester.widget<ConsoleScope2>(find.byType(ConsoleScope2)).notifier!;
    state.go(null);
    state.closeAnalyst();
    state.applyLive(Estate.fromJson(withWeb('STARTING')));
    await settle(tester);
    final LiveMap map = tester.widget<LiveMap>(find.byType(LiveMap));
    expect(map.scene.deploying['web'], 'STARTING');
    expect(map.scene.glyph('web')!.status, GlyphStatus.ok);

    // up and Ready: the halo goes
    state.applyLive(Estate.fromJson(liveEstateJson()));
    await settle(tester);
    expect(tester.widget<LiveMap>(find.byType(LiveMap)).scene.deploying.containsKey('web'), isFalse);
    await unmount(tester);
  });
}
