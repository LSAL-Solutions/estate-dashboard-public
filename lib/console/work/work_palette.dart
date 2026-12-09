import 'package:material_ui/material_ui.dart';

import '../live/palette.dart';
import '../model/work.dart';

/// The Work boards' colours beyond the live palette (boards 12–19). The neutrals, ink, ember,
/// brass and sea are LivePalette's; Work adds the families its states wear, each a dot, a
/// foreground and a container:
///
/// * running (sea): what an agent is doing now;
/// * waits on you (ember): a question, an alert, an inbox arrival;
/// * review, paused, P1 (brass): waiting on a reader;
/// * pass, filed, on track (moss): green only where something is done well.
///
/// Colour is never alone: every state also says its word.
class WorkPalette {
  const WorkPalette._();

  static const Color faint = Color(0xFFA19C93);
  static const Color soft = Color(0xFF57534C);
  static const Color track = Color(0xFFECE8E1);
  static const Color lane = Color(0xFFF6F4F0);
  static const Color backlog = Color(0xFFBDB7AB);
  static const Color todo = Color(0xFF8A857C);
  static const Color todoBar = Color(0xFFD3CDC2);

  static const Color runDot = Color(0xFF2F5F8A);
  static const Color runInk = Color(0xFF1F4A70);
  static const Color runSoft = Color(0xFFE3EBF3);
  static const Color runBorder = Color(0xFF9DB8D2);
  static const Color runLight = Color(0xFF86A9C9);

  static const Color askDot = Color(0xFFC8412B);
  static const Color askInk = Color(0xFF9C3320);
  static const Color askSoft = Color(0xFFF8E3DC);
  static const Color askGround = Color(0xFFFDF6F2);
  static const Color askBorder = Color(0xFFE2A593);
  static const Color askHair = Color(0xFFECD2C8);

  static const Color reviewDot = Color(0xFFB0892F);
  static const Color reviewInk = Color(0xFF6F5413);
  static const Color reviewSoft = Color(0xFFF6EAD0);

  static const Color passDot = Color(0xFF5B7F2A);
  static const Color passInk = Color(0xFF3F6B1F);
  static const Color passSoft = Color(0xFFE6EEDC);
  static const Color passHair = Color(0xFFC9D8BB);
  static const Color passDeep = Color(0xFF2F4F17);

  /// `#rrggbb` (or `rrggbb`) as a colour; muted when it does not read.
  static Color hex(String s) {
    final String h = s.replaceFirst('#', '');
    final int? v = int.tryParse(h.length == 6 ? 'FF$h' : h, radix: 16);
    return v == null ? LivePalette.muted : Color(v);
  }

  /// The dot a status wears in a column head or a lane.
  static Color statusDot(WorkStatus s) => switch (s) {
        WorkStatus.inbox => askDot,
        WorkStatus.backlog => backlog,
        WorkStatus.todo => todo,
        WorkStatus.doing => runDot,
        WorkStatus.review => reviewDot,
        WorkStatus.done => LivePalette.ink,
      };

  /// Who works an issue, as a dot: you in ink, an agent in sea, nobody (or the estate) faint.
  static Color assigneeDot(String who) => who == 'Leo' ? LivePalette.ink : const {'unassigned', 'from the estate'}.contains(who) ? backlog : runDot;

  /// A project's health in a word: its foreground and container.
  static (Color, Color) health(String h) => switch (h.toLowerCase()) {
        'on track' => (passInk, passSoft),
        'at risk' => (askInk, askSoft),
        _ => (reviewInk, reviewSoft),
      };
}
