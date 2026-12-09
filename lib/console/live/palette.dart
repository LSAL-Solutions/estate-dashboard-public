import 'package:material_ui/material_ui.dart';

/// The live estate's colours, as M3 roles over the house paper and ink.
///
/// Primary is ink; red (error) means failure and nothing else; brass is the warn role;
/// tertiary (sea) marks actors — the analyst and deploys; the nodes keep their own hues for
/// pod dots and terrain. Colour is never alone: shape, icon and line style say the same thing.
class LivePalette {
  const LivePalette._();

  static const Color paper = Color(0xFFFBFAF7);
  static const Color white = Color(0xFFFFFFFF);
  static const Color ink = Color(0xFF2A2825);
  static const Color inkSoft = Color(0xFF4A4740);
  static const Color muted = Color(0xFF6E6A63);
  static const Color hair = Color(0xFFE3DFD7);
  static const Color border = Color(0xFFD9D5CD);
  static const Color outline = Color(0xFFC9C3B8);
  static const Color quiet = Color(0xFFEFECE6);
  static const Color low = Color(0xFFF3F1EC);
  static const Color tonal = Color(0xFFDCD7CD);

  static const Color ember = Color(0xFFC8412B);
  static const Color emberDeep = Color(0xFFA3321F);
  static const Color emberSoft = Color(0xFFFBECE9);
  static const Color emberContainer = Color(0xFFFBE5E0);
  static const Color brass = Color(0xFFB0892F);
  static const Color brassDeep = Color(0xFF8A6A1F);
  static const Color brassSoft = Color(0xFFFBF5E8);
  static const Color sea = Color(0xFF2F5F8A);
  static const Color seaContainer = Color(0xFFD5E3F0);
  static const Color seaSoft = Color(0xFFE3EBF3);
  static const Color onSeaContainer = Color(0xFF10304D);

  /// spark1, spark2, spark3 (the service's `color` index).
  static const List<Color> nodes = [Color(0xFF2A7F8C), Color(0xFF7A4E9B), Color(0xFF5B7F2A), Color(0xFF4A5FA8)];
  static Color node(int i) => nodes[i % nodes.length];

  /// Field tints: prod, lab, platform, and every other namespace.
  static const Color fieldProd = Color(0xFFF7F5F0);
  static const Color fieldLab = Color(0xFFF1F4F4);
  static const Color fieldOps = Color(0xFFF4F3EF);
  static const Color field = Color(0xFFF6F5F1);

  /// Lake layers.
  static const Color gold = Color(0xFFF1E4C4);
  static const Color goldDeep = Color(0xFFEAD9AE);
  static const Color bronze = Color(0xFFE9DDCB);
  static const Color silver = Color(0xFFF6F5F1);
}
