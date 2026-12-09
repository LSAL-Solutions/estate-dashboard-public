import 'dart:math' as math;

import 'package:flutter/gestures.dart' show PointerDeviceKind, PointerScrollEvent, PointerSignalEvent;
import 'package:flutter/services.dart' show HardwareKeyboard;
import 'package:material_ui/material_ui.dart';

import '../widgets/floating_toolbar.dart';

/// The scale that fits `board` inside `slot` whole.
double fitScale(Size board, Size slot) => math.min(slot.width / board.width, slot.height / board.height);

/// The scale that fits `board`'s width to `slot`'s less `padding` (the room a floating control
/// keeps clear), never past 1:1: the viewport's default, with the top of the board in view and
/// the rest reached by panning. A board narrower than the slot is drawn at 1:1, not enlarged.
double widthFitScale(Size board, Size slot, {EdgeInsets padding = EdgeInsets.zero}) => math.min(1, (slot.width - padding.horizontal) / board.width);

/// A uniform scale with a translation. The z axis is scaled too: `InteractiveViewer` reads the
/// scale with `getMaxScaleOnAxis`, which would report 1 for any fit below 1 otherwise.
Matrix4 cameraMatrix(double s, double tx, double ty) => Matrix4(s, 0, 0, 0, 0, s, 0, 0, 0, 0, s, 0, tx, ty, 0, 1);

/// The camera that fits `rect` (board units) into `slot` less `padding`, with `pad` screen
/// pixels to spare on each side, centred in what is left, within the scale limits.
Matrix4 fitRectMatrix(Rect rect, Size slot, {double pad = 16, EdgeInsets padding = EdgeInsets.zero, double minScale = MapViewport.floorScale, double maxScale = MapViewport.maxScale, bool top = false}) {
  final Size room = padding.deflateSize(slot);
  final double w = math.max(1, rect.width), h = math.max(1, rect.height);
  final double s = math.min((room.width - 2 * pad) / w, (room.height - 2 * pad) / h).clamp(minScale, maxScale);
  // `top`: a tall room (a phone) keeps the board at its head, not floating in the middle third
  return cameraMatrix(s, padding.left + (room.width - w * s) / 2 - rect.left * s, padding.top + (top ? pad : (room.height - h * s) / 2) - rect.top * s);
}

/// The width fit: the board's left edge at the slot's left margin (after `padding`), its top at
/// the slot's top. A board drawn narrower than the slot is centred in the whole slot when that
/// keeps it clear of `padding`, else as close to the centre as it can be.
Matrix4 widthFitMatrix(Size board, Size slot, {EdgeInsets padding = EdgeInsets.zero}) {
  final double s = widthFitScale(board, slot, padding: padding);
  final double drawn = board.width * s;
  final double tx = ((slot.width - drawn) / 2).clamp(padding.left, math.max(padding.left, slot.width - padding.right - drawn));
  return cameraMatrix(s, tx, padding.top);
}

/// The viewport's `TransformationController` that also knows the slot it looks through, so the
/// map widget can fit a box into it (a double-tap on a namespace).
class MapCamera extends TransformationController {
  MapCamera([super.value]);

  /// The slot's size, set by the viewport on every layout; null before the first.
  Size? slot;

  /// The room the viewport keeps clear for floating controls (its `padding`), so a flight to a
  /// box lands beside them, not under them.
  EdgeInsets padding = EdgeInsets.zero;

  double get scale => value.getMaxScaleOnAxis();

  void Function(double factor)? _zoomBy;
  VoidCallback? _fit;

  /// Zoom about the centre of the clear room (the viewport showing this camera answers).
  void zoomBy(double factor) => _zoomBy?.call(factor);

  /// Fit the board back to the slot.
  void fitBoard() => _fit?.call();
}

/// A viewport for a map drawn on a fixed board: the board is fitted to the slot's width on first
/// sight (and whenever the board or the slot changes while nobody has touched it), then panned
/// and zoomed by the wheel, a trackpad pinch, the keys + − 0 and three buttons bottom-right in a
/// small vertical M3 floating toolbar. `overlay` is drawn in screen space over the board (a
/// hover card); the caller reads the board-to-screen transform from `controller`. Any change to
/// the controller from outside (a flight to a box) counts as a touch, so a later layout does not
/// refit over it. `padding` is the room floating controls over the slot keep (the Estate
/// toolbar at the right): the fit and the zoom centre leave it clear; the board still pans under.
class MapViewport extends StatefulWidget {
  const MapViewport({super.key, required this.board, required this.child, this.overlay, this.controller, this.padding = EdgeInsets.zero, this.showControls = true, this.contain = false});

  final Size board;
  final Widget child;
  final Widget? overlay;
  final TransformationController? controller;
  final EdgeInsets padding;

  /// The zoom group in the slot's corner; off where the zoom lives in a toolbar elsewhere
  /// (the live map's single floating toolbar drives the camera's [MapCamera.zoomBy]).
  final bool showControls;

  /// Fit the whole board (both sides, up to a little over 1:1) rather than its width; the live
  /// map is drawn to be seen whole.
  final bool contain;

  /// The zoom group's distance from the slot's bottom-right corner.
  static const double controlsInset = 12;

  static const double maxScale = 3;
  static const double floorScale = 0.25;
  static const double step = 1.25;

  @override
  State<MapViewport> createState() => _MapViewportState();
}

class _MapViewportState extends State<MapViewport> {
  late TransformationController _controller = widget.controller ?? TransformationController();
  final FocusNode _focus = FocusNode(debugLabel: 'Map viewport');
  bool _touched = false;
  Matrix4? _fitted;
  Size? _slot;
  Size? _board;
  double _fit = 1;
  Matrix4? _lastSet;

  double get _minScale => math.min(MapViewport.floorScale, _fit);

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onCamera);
  }

  @override
  void didUpdateWidget(MapViewport old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      _controller.removeListener(_onCamera);
      if (old.controller == null) _controller.dispose();
      _controller = widget.controller ?? TransformationController();
      _controller.addListener(_onCamera);
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onCamera);
    if (_controller case final MapCamera camera when camera._zoomBy == _zoomBy) {
      camera._zoomBy = null;
      camera._fit = null;
    }
    if (widget.controller == null) _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// The wheel: Ctrl or Cmd with the wheel zooms about the pointer; the wheel alone pans (Shift
  /// turns it sideways). Ctrl with the wheel and a trackpad pinch reach the viewer as scale
  /// events and zoom there; a trackpad's two-finger scroll pans there.
  void _onSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final HardwareKeyboard keys = HardwareKeyboard.instance;
    if (keys.isControlPressed || keys.isMetaPressed) {
      if (event.scrollDelta.dy != 0) _zoomAt(event.localPosition, math.exp(-event.scrollDelta.dy / 200));
      return;
    }
    if (event.kind == PointerDeviceKind.trackpad) return;
    final Offset d = keys.isShiftPressed ? Offset(event.scrollDelta.dy, event.scrollDelta.dx) : event.scrollDelta;
    final Matrix4 m = _controller.value;
    _set(cameraMatrix(m.getMaxScaleOnAxis(), m.storage[12] - d.dx, m.storage[13] - d.dy));
    _touched = true;
  }

  /// Zoom by `factor` keeping the board point under `at` where it is.
  void _zoomAt(Offset at, double factor) {
    final Matrix4 m = _controller.value;
    final double s = m.getMaxScaleOnAxis();
    final double s2 = (s * factor).clamp(_minScale, MapViewport.maxScale);
    final Offset t = Offset(m.storage[12], m.storage[13]);
    final Offset board = (at - t) / s;
    final Offset t2 = at - board * s2;
    _set(cameraMatrix(s2, t2.dx, t2.dy));
    _touched = true;
  }

  /// A camera value this viewport did not set itself is a touch.
  void _onCamera() {
    if (_lastSet == null || _controller.value != _lastSet) _touched = true;
  }

  void _set(Matrix4 m) {
    _lastSet = m;
    _controller.value = m;
  }

  /// The board's width to the slot's, the top in view.
  void _fitBoard() {
    final Size? slot = _slot;
    if (slot == null) return;
    final Matrix4 m = widget.contain ? fitRectMatrix(Offset.zero & widget.board, slot, pad: 6, padding: widget.padding, maxScale: 1.6, top: slot.height > slot.width * 1.2) : widthFitMatrix(widget.board, slot, padding: widget.padding);
    _fitted = m;
    _set(m);
  }

  void _refit() {
    _fitBoard();
    _touched = false;
  }

  /// Zoom by `factor` about the centre of the slot's clear room, within the scale limits.
  void _zoomBy(double factor) {
    final Size? slot = _slot;
    if (slot == null) return;
    final Matrix4 m = _controller.value;
    final double s = m.getMaxScaleOnAxis();
    final double s2 = (s * factor).clamp(_minScale, MapViewport.maxScale);
    final Offset c = widget.padding.deflateRect(Offset.zero & slot).center;
    final Offset t = Offset(m.storage[12], m.storage[13]);
    final Offset board = (c - t) / s;
    final Offset t2 = c - board * s2;
    _set(cameraMatrix(s2, t2.dx, t2.dy));
    _touched = true;
  }

  void _act(void Function() what) {
    _focus.requestFocus();
    what();
  }

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final Size slot = constraints.biggest;
        if (_controller case final MapCamera camera) {
          camera.slot = slot;
          camera.padding = widget.padding;
          camera._zoomBy = _zoomBy;
          camera._fit = _refit;
        }
        if (_slot != slot || _board != widget.board) {
          final bool first = _slot == null;
          // a new board is a new layout (the pane opened or closed and the map re-laid itself):
          // fit it whatever the camera was doing
          if (_board != null && _board != widget.board) _touched = false;
          _slot = slot;
          _board = widget.board;
          _fit = widget.contain ? fitRectMatrix(Offset.zero & widget.board, slot, pad: 6, padding: widget.padding, maxScale: 1.6).getMaxScaleOnAxis() : widthFitScale(widget.board, slot, padding: widget.padding);
          // a board still sitting where the last fit put it follows the slot (the pane opening
          // or closing); one the viewer moved stays where they put it
          if (!_touched || (_fitted != null && _controller.value == _fitted)) {
            // The first fit lands before anything listens to the camera; a later one waits for
            // the frame to end, so no listener (the viewer, a hover card, a toolbar readout) is
            // told mid-layout.
            if (first) {
              _fitBoard();
            } else {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) _fitBoard();
              });
            }
          }
        }
        return Stack(
          children: [
            Positioned.fill(
              child: CallbackShortcuts(
                bindings: {
                  const CharacterActivator('+'): () => _zoomBy(MapViewport.step),
                  const CharacterActivator('='): () => _zoomBy(MapViewport.step),
                  const CharacterActivator('-'): () => _zoomBy(1 / MapViewport.step),
                  const CharacterActivator('0'): _refit,
                },
                child: Focus(
                  focusNode: _focus,
                  child: Listener(
                    onPointerSignal: _onSignal,
                    child: InteractiveViewer(
                    transformationController: _controller,
                    constrained: false,
                    boundaryMargin: const EdgeInsets.all(double.infinity),
                    minScale: _minScale,
                    maxScale: MapViewport.maxScale,
                    clipBehavior: Clip.hardEdge,
                    trackpadScrollCausesScale: false,
                    // the wheel alone pans (see _onSignal); scale events (Ctrl with the wheel, a
                    // pinch) still zoom here
                    scaleFactor: double.infinity,
                    onInteractionStart: (_) {
                      _touched = true;
                      _focus.requestFocus();
                    },
                    child: SizedBox(width: widget.board.width, height: widget.board.height, child: widget.child),
                  ),
                  ),
                ),
              ),
            ),
            if (widget.overlay != null) Positioned.fill(child: widget.overlay!),
            if (widget.showControls)
              Positioned(
              right: MapViewport.controlsInset,
              bottom: MapViewport.controlsInset,
              child: FloatingToolbar(
                semanticLabel: 'Map zoom',
                children: [
                  FloatingToolbarButton(tooltip: 'Zoom in (+)', icon: Icons.add, onPressed: () => _act(() => _zoomBy(MapViewport.step))),
                  FloatingToolbarButton(tooltip: 'Zoom out (−)', icon: Icons.remove, onPressed: () => _act(() => _zoomBy(1 / MapViewport.step))),
                  FloatingToolbarButton(tooltip: 'Fit the board (0)', icon: Icons.fit_screen, onPressed: () => _act(_refit)),
                  const FloatingToolbarDivider(),
                  SizedBox(
                    height: 20,
                    child: Center(
                      child: ListenableBuilder(
                        listenable: _controller,
                        builder: (context, _) => Text('${(_controller.value.getMaxScaleOnAxis() * 100).round()}%', style: text.labelSmall!.copyWith(letterSpacing: 0.4, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
