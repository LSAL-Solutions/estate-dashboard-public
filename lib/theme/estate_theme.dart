import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';


/// The estate console's Material 3 theme, built from the board's tokens.
///
/// Board palette (EstateConsole.dc.html): ground #fbfaf7, ink #2a2825, muted
/// ink #6e6a63, hairline #e3dfd7, control border #d9d5cd, paper #ffffff, quiet
/// panel #efece6; accent options #c8412b (default), #2f5f8a, #b0892f.
/// Type: Archivo (body), Newsreader (display), IBM Plex Mono (runners, numbers).
class EstateTokens {
  const EstateTokens._();

  static const Color ground = Color(0xFFFBFAF7);
  static const Color paper = Color(0xFFFFFFFF);
  static const Color quiet = Color(0xFFEFECE6);
  static const Color hairline = Color(0xFFE3DFD7);
  static const Color border = Color(0xFFD9D5CD);
  static const Color ink = Color(0xFF2A2825);
  static const Color mutedInk = Color(0xFF6E6A63);

  /// The selected tonal container (M3 `secondaryContainer`): ink's hue at a container tone, so a
  /// selected toolbar button or chip reads as selected without borrowing the accent's red.
  static const Color tonal = Color(0xFFDCD7CD);

  /// The three accents the board offers as a prop.
  static const Map<String, Color> accents = {
    'ember': Color(0xFFC8412B),
    'sea': Color(0xFF2F5F8A),
    'brass': Color(0xFFB0892F),
  };

  /// The board's frame: 1440×900 at 14/24 padding, 10 gap, 52 header row.
  static const EdgeInsets framePadding = EdgeInsets.fromLTRB(24, 14, 24, 14);
  static const double frameGap = 10;
  static const double headerHeight = 52;
  static const double controlHeight = 36;
  static const double selectHeight = 32;
}

/// One shape scale for the console, from one knob (owner 2026-10-06: "round edges are too soft,
/// harden them a bit"): bars 1, tags 3, controls 6, cards 10, panes 16. Pills stay only for
/// Badge, StatePill and dots; tables, logs and code are square. Set once in the theme below and
/// used by name everywhere else: never a bare number.
class EstateShape {
  const EstateShape._();

  static const double k = 2;

  /// Progress bars, the drag handle, a tab's underline.
  static const double bar = 1;

  /// Tags, kbd hints, tooltips, the smallest chips.
  static const double tag = 1.5 * k;

  /// Buttons, inputs, chips, segmented buttons, icon buttons, list rows, the search field.
  static const double control = 3 * k;

  /// Menus, cards, node cards, trays, popovers, the toolbar, the FAB, the rail's indicator.
  static const double card = 5 * k;

  /// The panes, the compact sheet, the brief, dialogs, the key sheet.
  static const double pane = 8 * k;

  static const BorderRadius barRadius = BorderRadius.all(Radius.circular(bar));
  static const BorderRadius tagRadius = BorderRadius.all(Radius.circular(tag));
  static const BorderRadius controlRadius = BorderRadius.all(Radius.circular(control));
  static const BorderRadius cardRadius = BorderRadius.all(Radius.circular(card));
  static const BorderRadius paneRadius = BorderRadius.all(Radius.circular(pane));

  static const RoundedRectangleBorder controlBorder = RoundedRectangleBorder(borderRadius: controlRadius);
  static const RoundedRectangleBorder cardBorder = RoundedRectangleBorder(borderRadius: cardRadius);
  static const RoundedRectangleBorder paneBorder = RoundedRectangleBorder(borderRadius: paneRadius);

  /// A sheet rising from the foot, and one sliding in from the right.
  static const RoundedRectangleBorder paneTop = RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(pane)));
  static const RoundedRectangleBorder paneLeft = RoundedRectangleBorder(borderRadius: BorderRadius.horizontal(left: Radius.circular(pane)));
}

/// Extra colour roles the board uses that Material 3 does not name.
@immutable
class EstateColors extends ThemeExtension<EstateColors> {
  const EstateColors({
    required this.ground,
    required this.paper,
    required this.quiet,
    required this.hairline,
    required this.border,
    required this.mutedInk,
    required this.ok,
    required this.warn,
    required this.bad,
    this.nodes = nodePalette,
  });

  final Color ground;
  final Color paper;
  final Color quiet;
  final Color hairline;
  final Color border;
  final Color mutedInk;
  final Color ok;
  final Color warn;
  final Color bad;

  /// The cluster nodes' colours, indexed by the service's `color`: four mid-tone hues away from
  /// the three accents and the status roles, readable as a dot on paper and as a swatch.
  final List<Color> nodes;

  static const List<Color> nodePalette = [Color(0xFF2A7F8C), Color(0xFF7A4E9B), Color(0xFF5B7F2A), Color(0xFF4A5FA8)];

  /// The colour for a node's `color` index.
  Color node(int index) => nodes[index % nodes.length];

  static const light = EstateColors(
    ground: EstateTokens.ground,
    paper: EstateTokens.paper,
    quiet: EstateTokens.quiet,
    hairline: EstateTokens.hairline,
    border: EstateTokens.border,
    mutedInk: EstateTokens.mutedInk,
    ok: Color(0xFF2E7D4F),
    warn: Color(0xFFB0892F),
    bad: Color(0xFFC8412B),
  );

  @override
  EstateColors copyWith({
    Color? ground,
    Color? paper,
    Color? quiet,
    Color? hairline,
    Color? border,
    Color? mutedInk,
    Color? ok,
    Color? warn,
    Color? bad,
    List<Color>? nodes,
  }) {
    return EstateColors(
      ground: ground ?? this.ground,
      paper: paper ?? this.paper,
      quiet: quiet ?? this.quiet,
      hairline: hairline ?? this.hairline,
      border: border ?? this.border,
      mutedInk: mutedInk ?? this.mutedInk,
      ok: ok ?? this.ok,
      warn: warn ?? this.warn,
      bad: bad ?? this.bad,
      nodes: nodes ?? this.nodes,
    );
  }

  @override
  EstateColors lerp(EstateColors? other, double t) {
    if (other == null) return this;
    return EstateColors(
      ground: Color.lerp(ground, other.ground, t)!,
      paper: Color.lerp(paper, other.paper, t)!,
      quiet: Color.lerp(quiet, other.quiet, t)!,
      hairline: Color.lerp(hairline, other.hairline, t)!,
      border: Color.lerp(border, other.border, t)!,
      mutedInk: Color.lerp(mutedInk, other.mutedInk, t)!,
      ok: Color.lerp(ok, other.ok, t)!,
      warn: Color.lerp(warn, other.warn, t)!,
      bad: Color.lerp(bad, other.bad, t)!,
      nodes: nodes.length == other.nodes.length ? [for (final (i, c) in nodes.indexed) Color.lerp(c, other.nodes[i], t)!] : (t < 0.5 ? nodes : other.nodes),
    );
  }
}

extension EstateThemeX on BuildContext {
  EstateColors get estate => Theme.of(this).extension<EstateColors>()!;
  TextStyle get runner => Theme.of(this).textTheme.labelSmall!;
  TextStyle get mono => GoogleFonts.ibmPlexMono(
        fontSize: 12,
        fontFeatures: const [FontFeature.tabularFigures()],
        color: Theme.of(this).colorScheme.onSurface,
      );
}

/// Builds the light theme for one accent. Material 3 roles are mapped from the
/// board: surface = ground, surfaceContainerLowest = paper, outlineVariant =
/// hairline, outline = control border, onSurfaceVariant = muted ink,
/// secondaryContainer = the neutral tonal container with ink on it.
ThemeData estateTheme({Color accent = EstateTokens.ink, Color? primary}) {
  final Color brand = primary ?? EstateTokens.accents['ember']!;
  final ColorScheme scheme = ColorScheme.fromSeed(
    seedColor: brand,
    brightness: Brightness.light,
    dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
  ).copyWith(
    primary: brand,
    onPrimary: Colors.white,
    surface: EstateTokens.ground,
    onSurface: EstateTokens.ink,
    surfaceContainerLowest: EstateTokens.paper,
    surfaceContainerLow: EstateTokens.ground,
    surfaceContainer: EstateTokens.quiet,
    surfaceContainerHigh: const Color(0xFFE9E5DE),
    surfaceContainerHighest: const Color(0xFFE3DFD7),
    onSurfaceVariant: EstateTokens.mutedInk,
    // Selection is drawn in ink, red is for alerts: the seed's secondary container (a salmon
    // under ember) gives way to a neutral container with ink on it.
    secondaryContainer: EstateTokens.tonal,
    onSecondaryContainer: EstateTokens.ink,
    outline: EstateTokens.border,
    outlineVariant: EstateTokens.hairline,
    error: const Color(0xFFC8412B),
    // Tertiary marks actors: the analyst and deploys.
    tertiary: const Color(0xFF2F5F8A),
    onTertiary: Colors.white,
    tertiaryContainer: const Color(0xFFD5E3F0),
    onTertiaryContainer: const Color(0xFF10304D),
  );

  final TextTheme body = GoogleFonts.archivoTextTheme();
  final TextTheme text = body.copyWith(
    displayLarge: GoogleFonts.newsreader(fontSize: 40, height: 1.12, fontWeight: FontWeight.w500),
    displayMedium: GoogleFonts.newsreader(fontSize: 32, height: 1.15, fontWeight: FontWeight.w500),
    displaySmall: GoogleFonts.newsreader(fontSize: 26, height: 1.2, fontWeight: FontWeight.w500),
    headlineSmall: GoogleFonts.archivo(fontSize: 18, fontWeight: FontWeight.w600),
    titleMedium: GoogleFonts.archivo(fontSize: 14, fontWeight: FontWeight.w600),
    titleSmall: GoogleFonts.archivo(fontSize: 12.5, fontWeight: FontWeight.w600),
    bodyLarge: GoogleFonts.archivo(fontSize: 14, height: 1.5),
    bodyMedium: GoogleFonts.archivo(fontSize: 12.5, height: 1.45),
    bodySmall: GoogleFonts.archivo(fontSize: 11.5, height: 1.4),
    labelLarge: GoogleFonts.archivo(fontSize: 12, fontWeight: FontWeight.w500),
    labelMedium: GoogleFonts.ibmPlexMono(fontSize: 10.5, letterSpacing: 1.0),
    // The board's ".run" caption: mono, 9px, 0.16em tracking, muted ink.
    labelSmall: GoogleFonts.ibmPlexMono(fontSize: 9, letterSpacing: 1.44, color: EstateTokens.mutedInk, fontWeight: FontWeight.w500),
  ).apply(bodyColor: EstateTokens.ink, displayColor: EstateTokens.ink);

  const RoundedRectangleBorder control = EstateShape.controlBorder;

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: EstateTokens.ground,
    canvasColor: EstateTokens.ground,
    textTheme: text,
    visualDensity: VisualDensity.compact,
    splashFactory: InkSparkle.splashFactory,
    extensions: const [EstateColors.light],
    dividerTheme: const DividerThemeData(color: EstateTokens.hairline, thickness: 1, space: 1),
    appBarTheme: const AppBarTheme(backgroundColor: EstateTokens.ground, foregroundColor: EstateTokens.ink, elevation: 0, scrolledUnderElevation: 0),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        visualDensity: VisualDensity.compact,
        minimumSize: const WidgetStatePropertyAll(Size(0, 34)),
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 12)),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        // M3: a fully rounded group, the selected segment in the secondary container with ink on it.
        shape: const WidgetStatePropertyAll(EstateShape.controlBorder),
        side: const WidgetStatePropertyAll(BorderSide(color: EstateTokens.border)),
        textStyle: WidgetStatePropertyAll(text.labelLarge!.copyWith(fontSize: 13, fontWeight: FontWeight.w600)),
        backgroundColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.selected) ? EstateTokens.tonal : EstateTokens.paper),
        foregroundColor: const WidgetStatePropertyAll(EstateTokens.ink),
        iconColor: const WidgetStatePropertyAll(EstateTokens.ink),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: EstateTokens.ink,
        backgroundColor: EstateTokens.paper,
        side: const BorderSide(color: EstateTokens.ink),
        shape: control,
        minimumSize: const Size(0, EstateTokens.controlHeight),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        textStyle: text.labelLarge,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(shape: control, minimumSize: const Size(0, EstateTokens.controlHeight), textStyle: text.labelLarge),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: EstateTokens.ink, shape: control, minimumSize: const Size(0, EstateTokens.controlHeight), textStyle: text.labelLarge),
    ),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: EstateTokens.paper,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      border: OutlineInputBorder(borderRadius: EstateShape.controlRadius, borderSide: const BorderSide(color: EstateTokens.border)),
      enabledBorder: OutlineInputBorder(borderRadius: EstateShape.controlRadius, borderSide: const BorderSide(color: EstateTokens.border)),
      focusedBorder: OutlineInputBorder(borderRadius: EstateShape.controlRadius, borderSide: const BorderSide(color: EstateTokens.ink, width: 2)),
      hintStyle: text.bodyMedium!.copyWith(color: EstateTokens.mutedInk),
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: const WidgetStatePropertyAll(EstateTokens.paper),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        elevation: const WidgetStatePropertyAll(3),
        side: const WidgetStatePropertyAll(BorderSide(color: EstateTokens.border)),
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: EstateShape.cardRadius)),
        padding: const WidgetStatePropertyAll(EdgeInsets.all(6)),
      ),
    ),
    menuButtonTheme: MenuButtonThemeData(
      style: MenuItemButton.styleFrom(
        minimumSize: const Size(0, 36),
        shape: RoundedRectangleBorder(borderRadius: EstateShape.controlRadius),
        textStyle: text.bodyMedium,
        foregroundColor: EstateTokens.ink,
      ),
    ),
    dropdownMenuTheme: DropdownMenuThemeData(
      textStyle: GoogleFonts.ibmPlexMono(fontSize: 11.5, color: EstateTokens.ink),
      inputDecorationTheme: InputDecorationTheme(
        isDense: true,
        filled: true,
        fillColor: EstateTokens.paper,
        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        constraints: const BoxConstraints.tightFor(height: EstateTokens.selectHeight),
        border: OutlineInputBorder(borderRadius: EstateShape.controlRadius, borderSide: const BorderSide(color: EstateTokens.border)),
        enabledBorder: OutlineInputBorder(borderRadius: EstateShape.controlRadius, borderSide: const BorderSide(color: EstateTokens.border)),
        focusedBorder: OutlineInputBorder(borderRadius: EstateShape.controlRadius, borderSide: const BorderSide(color: EstateTokens.ink, width: 2)),
      ),
    ),
    cardTheme: CardThemeData(
      color: EstateTokens.paper,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: EstateShape.cardRadius, side: const BorderSide(color: EstateTokens.border)),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: EstateTokens.paper,
      side: const BorderSide(color: EstateTokens.border),
      shape: EstateShape.controlBorder,
      labelStyle: text.labelLarge,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: const BoxDecoration(color: EstateTokens.ink, borderRadius: EstateShape.tagRadius),
      textStyle: text.bodySmall!.copyWith(color: EstateTokens.ground),
    ),
    iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(shape: EstateShape.controlBorder)),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(shape: EstateShape.cardBorder),
    navigationRailTheme: const NavigationRailThemeData(indicatorShape: EstateShape.cardBorder),
    navigationBarTheme: const NavigationBarThemeData(indicatorShape: EstateShape.cardBorder),
    searchBarTheme: const SearchBarThemeData(shape: WidgetStatePropertyAll(EstateShape.controlBorder)),
    dialogTheme: const DialogThemeData(shape: EstateShape.paneBorder),
    bottomSheetTheme: const BottomSheetThemeData(shape: EstateShape.paneTop),
    listTileTheme: const ListTileThemeData(shape: EstateShape.controlBorder),
    focusColor: EstateTokens.ink,
  );
}
