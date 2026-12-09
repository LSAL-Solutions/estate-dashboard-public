import 'dart:math' as math;

import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'palette.dart';

/// A drawing on a board 1000 wide whose height follows the pane: the scale and offset that fit
/// it, centred, and the way back from a pointer to the board.
class BoardFit {
  BoardFit(Size size, this.height, {this.width = 1000})
      : scale = math.min(size.width / width, size.height / height),
        offset = Offset.zero {
    offset = Offset((size.width - width * scale) / 2, (size.height - height * scale) / 2);
  }

  final double width;
  final double height;
  final double scale;
  Offset offset;

  /// The board's height for a pane, between [min] and [max].
  static double heightFor(Size size, {double min = 600, double max = 820, double width = 1000}) => (width * size.height / math.max(1, size.width)).clamp(min, max);

  Offset toBoard(Offset local) => (local - offset) / scale;

  void apply(Canvas canvas) {
    canvas.translate(offset.dx, offset.dy);
    canvas.scale(scale);
  }
}

/// Text on a board that repaints every frame: each label laid out once and kept.
class BoardLabels {
  final Map<String, TextPainter> _cache = {};

  void dispose() {
    for (final tp in _cache.values) {
      tp.dispose();
    }
    _cache.clear();
  }

  /// Draws [text] centred vertically on [at]; [align] places it left, centre or right of it.
  /// [halo] paints a paper-coloured outline under it so it reads over lines.
  Size draw(Canvas canvas, Offset at, String text,
      {double size = 10, FontWeight weight = FontWeight.w400, Color color = LivePalette.ink, bool mono = true, TextAlign align = TextAlign.left, double spacing = 0, Color? halo}) {
    final String key = '$text|$size|${weight.value}|${color.toARGB32()}|$mono|$spacing|${halo?.toARGB32()}';
    final TextPainter tp = _cache[key] ??= TextPainter(
      text: TextSpan(
        text: text,
        style: (mono ? GoogleFonts.ibmPlexMono : GoogleFonts.archivo)(
          fontSize: size,
          fontWeight: weight,
          letterSpacing: spacing,
          color: halo == null ? color : null,
          foreground: halo == null ? null : (Paint()..color = color),
          shadows: halo == null ? null : [for (final o in const [Offset(1.4, 0), Offset(-1.4, 0), Offset(0, 1.4), Offset(0, -1.4)]) Shadow(color: halo, offset: o)],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final double dx = switch (align) { TextAlign.center => -tp.width / 2, TextAlign.right => -tp.width, _ => 0 };
    tp.paint(canvas, at + Offset(dx, -tp.height / 2));
    return tp.size;
  }
}

Paint boardStroke(Color c, double w) => Paint()
  ..style = PaintingStyle.stroke
  ..strokeWidth = w
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round
  ..color = c;
