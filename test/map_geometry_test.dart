import 'package:estate_dashboard/console/maps/map_viewport.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The pure geometry behind the map's camera: the width fit and the fit to a box. Nothing here
/// paints.
void main() {
  group('the camera', () {
    test('the width fit and the fit to a box', () {
      const Size board = Size(1200, 900);
      const Size slot = Size(844, 534);
      expect(widthFitScale(board, slot), closeTo(844 / 1200, 1e-9));
      final Matrix4 wf = widthFitMatrix(board, slot);
      expect(wf.getMaxScaleOnAxis(), closeTo(844 / 1200, 1e-9));
      expect(wf.storage[12], closeTo(0, 1e-9));
      expect(wf.storage[13], 0);

      const Rect box = Rect.fromLTWH(160, 60, 500, 400);
      final Matrix4 m = fitRectMatrix(box, slot);
      expect(m.getMaxScaleOnAxis(), closeTo((534 - 32) / 400, 1e-9));
      // The box's centre lands on the slot's centre.
      final Offset c = MatrixUtils.transformPoint(m, box.center);
      expect(c.dx, closeTo(422, 1e-6));
      expect(c.dy, closeTo(267, 1e-6));
      // Within the scale limits either way.
      expect(fitRectMatrix(const Rect.fromLTWH(0, 0, 10, 10), slot).getMaxScaleOnAxis(), MapViewport.maxScale);
      expect(fitRectMatrix(const Rect.fromLTWH(0, 0, 100000, 10), slot).getMaxScaleOnAxis(), MapViewport.floorScale);
    });
  });
}
