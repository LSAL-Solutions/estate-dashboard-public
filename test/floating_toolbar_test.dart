import 'package:estate_dashboard/console/widgets/floating_toolbar.dart';
import 'package:estate_dashboard/theme/estate_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  setUpAll(noRuntimeFonts);

  Widget host(Widget toolbar, {String accent = 'ember'}) => MaterialApp(
        theme: estateTheme(primary: EstateTokens.accents[accent]),
        home: Scaffold(body: Center(child: toolbar)),
      );

  FloatingToolbar sample({Axis axis = Axis.vertical}) => FloatingToolbar(
        axis: axis,
        semanticLabel: 'Sample tools',
        children: [
          FloatingToolbarButton(icon: Icons.add, tooltip: 'Plain', onPressed: () {}),
          FloatingToolbarButton(icon: Icons.history, tooltip: 'Toggle on', selected: true, onPressed: () {}),
          const FloatingToolbarDivider(),
          FloatingToolbarButton(icon: Icons.layers_outlined, selectedIcon: Icons.layers, tooltip: 'Menu open', expanded: true, badge: '2', onPressed: () {}),
          FloatingToolbarButton(icon: Icons.filter_list, tooltip: 'Dot', badge: '', onPressed: () {}),
          const FloatingToolbarButton(icon: Icons.remove, tooltip: 'Disabled'),
        ],
      );

  /// The container: the first Material under the toolbar (each button has its own below it).
  Material container(WidgetTester tester) => tester.widget<Material>(find.descendant(of: find.byType(FloatingToolbar), matching: find.byType(Material)).first);

  /// A button's own Material (its container colour) and its icon's colour.
  Material buttonMaterial(WidgetTester tester, String tooltip) => tester.widget<Material>(find.descendant(of: find.descendant(of: find.byTooltip(tooltip), matching: find.byType(IconButton)), matching: find.byType(Material)).first);
  Color? iconColor(WidgetTester tester, IconData icon) => IconTheme.of(tester.element(find.byIcon(icon))).color;

  testWidgets('the container is the M3 floating toolbar at the console\'s card corners, surfaceContainer, level 3, 64 dp across with 8 dp padding and 48 dp buttons', (tester) async {
    await tester.pumpWidget(host(sample()));
    final ColorScheme scheme = Theme.of(tester.element(find.byType(FloatingToolbar))).colorScheme;
    final Material m = container(tester);
    expect(m.shape, EstateShape.cardBorder);
    expect(m.color, scheme.surfaceContainer);
    expect(m.elevation, FloatingToolbar.containerElevation);
    expect(FloatingToolbar.containerElevation, 6, reason: 'level 3');
    expect(m.surfaceTintColor, Colors.transparent);
    expect(m.shadowColor, scheme.shadow);

    expect(tester.getSize(find.byType(FloatingToolbar)).width, FloatingToolbar.containerExtent);
    expect(FloatingToolbar.containerExtent, 64);
    expect(FloatingToolbar.containerPadding, 8);
    expect(tester.getSize(find.descendant(of: find.byTooltip('Plain'), matching: find.byType(IconButton))), const Size.square(48));
    // The first button sits 8 dp in from the container's top-left.
    final Offset origin = tester.getTopLeft(find.byType(FloatingToolbar));
    expect(tester.getTopLeft(find.descendant(of: find.byTooltip('Plain'), matching: find.byType(IconButton))) - origin, const Offset(8, 8));

    // Content in onSurfaceVariant on a transparent button; disabled at 38% of onSurface.
    expect(buttonMaterial(tester, 'Plain').color, Colors.transparent);
    expect(iconColor(tester, Icons.add), scheme.onSurfaceVariant);
    expect(iconColor(tester, Icons.remove), scheme.onSurface.withValues(alpha: 0.38));
    expect(find.bySemanticsLabel('Sample tools'), findsOneWidget);
  });

  testWidgets('a toggle that is on and a button whose menu is open take secondaryContainer, never primary', (tester) async {
    for (final accent in EstateTokens.accents.keys) {
      await tester.pumpWidget(host(sample(), accent: accent));
      await tester.pump();
      final ColorScheme scheme = Theme.of(tester.element(find.byType(FloatingToolbar))).colorScheme;
      for (final (tooltip, icon) in [('Toggle on', Icons.history), ('Menu open', Icons.layers)]) {
        final Color? fill = buttonMaterial(tester, tooltip).color;
        expect(fill, scheme.secondaryContainer, reason: '$accent · $tooltip');
        expect(fill, isNot(scheme.primary));
        expect(fill, isNot(scheme.primaryContainer));
        expect(iconColor(tester, icon), scheme.onSecondaryContainer);
        expect(iconColor(tester, icon), isNot(scheme.primary));
      }
      // The container role is the theme's neutral, the same under every accent: selection is ink.
      expect(scheme.secondaryContainer, EstateTokens.tonal);
      expect(scheme.onSecondaryContainer, EstateTokens.ink);
    }
    // The open menu's trigger shows its selected (filled) icon and says it is expanded.
    expect(find.byIcon(Icons.layers), findsOneWidget);
    expect(find.byIcon(Icons.layers_outlined), findsNothing);
    expect(tester.getSemantics(find.byTooltip('Menu open')), isSemantics(isExpanded: true, hasExpandedState: true, isButton: true, hasEnabledState: true, isEnabled: true, isFocusable: true, hasTapAction: true, hasFocusAction: true, tooltip: 'Menu open'));
  });

  testWidgets('badges are drawn in ink: a label, or a small dot', (tester) async {
    await tester.pumpWidget(host(sample()));
    final ColorScheme scheme = Theme.of(tester.element(find.byType(FloatingToolbar))).colorScheme;
    final Iterable<Badge> badges = tester.widgetList<Badge>(find.byType(Badge));
    expect(badges, hasLength(2));
    for (final b in badges) {
      expect(b.backgroundColor, scheme.onSurface);
      expect(b.backgroundColor, isNot(scheme.error));
    }
    expect(find.descendant(of: find.byType(Badge), matching: find.text('2')), findsOneWidget);
    expect(badges.where((b) => b.label == null), hasLength(1));
  });

  test("a vertical toolbar's tooltip opens beside it: right when it fits, else left, centred on the button", () {
    TooltipPositionContext at(double x) => TooltipPositionContext(target: Offset(x, 300), targetSize: const Size.square(48), tooltipSize: const Size(200, 24), verticalOffset: 0, overlaySize: const Size(1600, 1000));
    // A button 48 dp wide centred at x: its edge is 24 away, the toolbar's edge 8 more, then 4.
    expect(FloatingToolbarButton.beside(at(80)), const Offset(80 + 24 + 12, 288));
    expect(FloatingToolbarButton.beside(at(1560)), const Offset(1560 - 24 - 12 - 200, 288));
  });

  testWidgets('horizontal: 64 dp high, the divider runs across the row', (tester) async {
    await tester.pumpWidget(host(sample(axis: Axis.horizontal)));
    expect(tester.getSize(find.byType(FloatingToolbar)).height, FloatingToolbar.containerExtent);
    expect(find.byType(VerticalDivider), findsOneWidget);
    expect(find.byType(Divider), findsNothing);
  });
}
