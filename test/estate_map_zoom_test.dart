import 'package:estate_dashboard/console/maps/map_viewport.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  setUpAll(noRuntimeFonts);

  Widget host(Size slot, MapCamera camera, {Size board = const Size(1200, 900)}) => MaterialApp(
        home: Center(
          child: SizedBox(width: slot.width, height: slot.height, child: MapViewport(board: board, controller: camera, child: const SizedBox())),
        ),
      );

  testWidgets('the viewport fits a 1200×900 board to an 844×620 slot by width with the top in view, zooms by the button and refits on 0', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    final MapCamera camera = MapCamera();
    addTearDown(camera.dispose);
    const Size board = Size(1200, 900);
    const Size slot = Size(844, 620);
    await tester.pumpWidget(host(slot, camera));
    await tester.pump();

    // The width fit, not the whole-board fit: 70%, the board's top at the slot's top.
    final double fit = slot.width / board.width;
    expect(widthFitScale(board, slot), closeTo(fit, 1e-9));
    expect(fitScale(board, slot), lessThan(fit));
    expect(camera.scale, closeTo(fit, 1e-9));
    expect(camera.value.storage[12], closeTo(0, 1e-6));
    expect(camera.value.storage[13], closeTo(0, 1e-6));
    expect(camera.slot, slot);
    expect(find.text('${(fit * 100).round()}%'), findsOneWidget);

    await tester.tap(find.byTooltip('Zoom in (+)'));
    await tester.pump();
    expect(camera.scale, closeTo(fit * MapViewport.step, 1e-9));
    expect(find.text('${(fit * MapViewport.step * 100).round()}%'), findsOneWidget);

    await tester.tap(find.byTooltip('Zoom out (−)'));
    await tester.pump();
    expect(camera.scale, closeTo(fit, 1e-9));

    await tester.tap(find.byTooltip('Zoom in (+)'));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.digit0, character: '0');
    await tester.pump();
    expect(camera.scale, closeTo(fit, 1e-9));

    await tester.sendKeyEvent(LogicalKeyboardKey.equal, character: '+');
    await tester.pump();
    expect(camera.scale, closeTo(fit * MapViewport.step, 1e-9));

    await tester.tap(find.byTooltip('Fit the board (0)'));
    await tester.pump();
    expect(camera.scale, closeTo(fit, 1e-9));

    // A camera moved from outside (a flight to a box) counts as a touch: a new slot does not
    // refit over it; the Fit button returns to the width fit of the new slot.
    camera.value = fitRectMatrix(const Rect.fromLTWH(160, 60, 500, 400), slot);
    await tester.pump();
    const Size narrower = Size(800, 600);
    await tester.pumpWidget(host(narrower, camera));
    await tester.pump();
    expect(camera.scale, closeTo(fitRectMatrix(const Rect.fromLTWH(160, 60, 500, 400), slot).getMaxScaleOnAxis(), 1e-9));
    await tester.tap(find.byTooltip('Fit the board (0)'));
    await tester.pump();
    expect(camera.scale, closeTo(widthFitScale(board, narrower), 1e-9));

    await unmount(tester);
  });
}
