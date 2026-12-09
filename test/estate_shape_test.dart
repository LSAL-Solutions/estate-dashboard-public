import 'package:estate_dashboard/console/console_state.dart';
import 'package:estate_dashboard/console/frame/live_frame.dart';
import 'package:estate_dashboard/main.dart';
import 'package:estate_dashboard/theme/estate_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

/// One shape scale from one knob: bars 1, tags 3, controls 6, cards 10, panes 16, set in the theme
/// and used by name; pills stay only for Badge, StatePill and dots.
void main() {
  setUpAll(noRuntimeFonts);

  test('the scale comes from one knob', () {
    expect(EstateShape.k, 2);
    expect(EstateShape.bar, 1);
    expect(EstateShape.tag, 3);
    expect(EstateShape.control, 6);
    expect(EstateShape.card, 10);
    expect(EstateShape.pane, 16);
    expect(EstateShape.controlBorder.borderRadius, BorderRadius.circular(6));
    expect(EstateShape.paneTop.borderRadius, const BorderRadius.vertical(top: Radius.circular(16)));
  });

  test('the theme sets every M3 shape the console relies on', () {
    final ThemeData t = estateTheme(primary: EstateTokens.ink);
    expect(t.segmentedButtonTheme.style!.shape!.resolve({}), EstateShape.controlBorder);
    expect(t.chipTheme.shape, EstateShape.controlBorder);
    expect(t.outlinedButtonTheme.style!.shape!.resolve({}), EstateShape.controlBorder);
    expect(t.filledButtonTheme.style!.shape!.resolve({}), EstateShape.controlBorder);
    expect(t.iconButtonTheme.style!.shape!.resolve({}), EstateShape.controlBorder);
    expect(t.searchBarTheme.shape!.resolve({}), EstateShape.controlBorder);
    expect(t.menuTheme.style!.shape!.resolve({}), const RoundedRectangleBorder(borderRadius: EstateShape.cardRadius));
    expect((t.cardTheme.shape! as RoundedRectangleBorder).borderRadius, EstateShape.cardRadius);
    expect(t.floatingActionButtonTheme.shape, EstateShape.cardBorder);
    expect(t.navigationRailTheme.indicatorShape, EstateShape.cardBorder);
    expect(t.navigationBarTheme.indicatorShape, EstateShape.cardBorder);
    expect(t.dialogTheme.shape, EstateShape.paneBorder);
    expect(t.bottomSheetTheme.shape, EstateShape.paneTop);
    expect((t.inputDecorationTheme.border! as OutlineInputBorder).borderRadius, EstateShape.controlRadius);
    expect((t.tooltipTheme.decoration! as BoxDecoration).borderRadius, EstateShape.tagRadius);
  });

  test('the panes sit at the pane radius, not the M3 28', () {
    expect(TwoPanes.primaryDecoration.borderRadius, EstateShape.paneRadius);
    expect(TwoPanes.supportingDecoration.borderRadius, EstateShape.paneRadius);
  });

  testWidgets('nothing in the console is a pill except badges, state pills and dots', (tester) async {
    await pumpConsole(tester, const EstateApp());
    await tester.tap(find.text('Got it · open the console'));
    await settle(tester);
    final ConsoleState state = tester.widget<ConsoleScope2>(find.byType(ConsoleScope2)).notifier!;
    for (final view in [ConsoleView.estate, ConsoleView.delivery, ConsoleView.work]) {
      state.pickView(view);
      await settle(tester);
      // a Badge is allowed its pill; nothing else is
      final List<Element> stadiums = find.byWidgetPredicate((w) => (w is Material && w.shape is StadiumBorder) || (w is InkWell && w.customBorder is StadiumBorder) || (w is Container && w.decoration is ShapeDecoration && (w.decoration! as ShapeDecoration).shape is StadiumBorder)).evaluate().where((e) => e.findAncestorWidgetOfExactType<Badge>() == null).toList();
      expect(stadiums, isEmpty, reason: '${view.label} draws a pill outside Badge/StatePill');
    }
  });
}
