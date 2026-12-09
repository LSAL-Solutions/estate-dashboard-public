import 'package:material_ui/material_ui.dart';

import '../maps/map_viewport.dart';
import '../rails/estate_toolbar.dart' show ScaleReadout;
import '../widgets/floating_toolbar.dart';

/// A drawing seen the way the Estate map is seen: fitted whole into its room (larger when the
/// pane closes and the room widens), Ctrl or Cmd with the wheel zooms about the pointer, the
/// wheel and a drag pan, and a small floating toolbar on the right, centred down it, zooms in,
/// out and back to the fit, with the scale under it (the right, clear of the navigation rail on
/// the window's left). The [child] is the board at its own size, in board units.
class ZoomableBoard extends StatefulWidget {
  const ZoomableBoard({super.key, required this.board, required this.child});

  final Size board;
  final Widget child;

  /// The toolbar's lane on the right; a phone pinches instead and keeps the width.
  static double inset(BuildContext context) => MediaQuery.sizeOf(context).width < 600 ? 0 : 76;

  /// The room a drawing has inside [constraints], clear of the toolbar's lane.
  static Size room(BuildContext context, BoxConstraints constraints) => Size(constraints.maxWidth - inset(context), constraints.maxHeight);

  @override
  State<ZoomableBoard> createState() => _ZoomableBoardState();
}

class _ZoomableBoardState extends State<ZoomableBoard> {
  final MapCamera _camera = MapCamera();

  @override
  void dispose() {
    _camera.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final double inset = ZoomableBoard.inset(context);
    return Stack(
      children: [
        Positioned.fill(
          child: MapViewport(
            board: widget.board,
            controller: _camera,
            padding: EdgeInsets.only(right: inset),
            showControls: false,
            contain: true,
            child: widget.child,
          ),
        ),
        if (inset > 0)
          Positioned(
            right: 0,
            top: 8,
            bottom: 8,
            child: Align(
              alignment: Alignment.centerRight,
              child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: ZoomToolbar(camera: _camera)),
            ),
          ),
      ],
    );
  }
}

/// The zoom group on its own: in, out, the fit, and the scale.
class ZoomToolbar extends StatelessWidget {
  const ZoomToolbar({super.key, required this.camera});
  final MapCamera camera;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return FloatingToolbar(
      semanticLabel: 'Zoom',
      children: [
        FloatingToolbarButton(icon: Icons.add, tooltip: 'Zoom in (+, or Ctrl/Cmd with the wheel)', onPressed: () => camera.zoomBy(MapViewport.step)),
        FloatingToolbarButton(icon: Icons.remove, tooltip: 'Zoom out (−)', onPressed: () => camera.zoomBy(1 / MapViewport.step)),
        FloatingToolbarButton(icon: Icons.fit_screen, tooltip: 'Fit the drawing (0)', onPressed: camera.fitBoard),
        SizedBox(
          height: 22,
          child: Center(child: ScaleReadout(camera: camera, style: theme.textTheme.labelSmall!.copyWith(letterSpacing: 0.4, color: theme.colorScheme.onSurfaceVariant))),
        ),
      ],
    );
  }
}
