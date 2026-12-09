import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'console/console_shell.dart';
import 'console/visit/browser.dart' as browser;
import 'console/visit/visit_link.dart';
import 'theme/estate_theme.dart';

Future<void> main() async {
  // the visitor view (/visit/) reads and rewrites its own fragment: Flutter's routing keeps out of it
  if (VisitLink.parse(browser.currentUri(), marked: browser.visitorPage()).visitor) browser.ownTheAddress();
  WidgetsFlutterBinding.ensureInitialized();
  // the faces ship with the app (assets/google_fonts): a weight that is not bundled falls back to one that
  // is, never to fonts.gstatic.com (the visitor view asks nothing of anyone else)
  GoogleFonts.config.allowRuntimeFetching = false;
  // The fonts ship with the app (assets/google_fonts). Wait for them before the first frame, so no
  // chip, dropdown or label is measured with a fallback font and keeps that width (clipped words).
  try {
    await GoogleFonts.pendingFonts([
      GoogleFonts.ibmPlexMono(),
      GoogleFonts.ibmPlexMono(fontWeight: FontWeight.w500),
      GoogleFonts.archivo(),
      GoogleFonts.archivo(fontWeight: FontWeight.w500),
      GoogleFonts.archivo(fontWeight: FontWeight.w600),
      GoogleFonts.newsreader(),
      GoogleFonts.newsreader(fontWeight: FontWeight.w500),
    ]).timeout(const Duration(seconds: 3));
  } catch (_) {
    // a slow or missing font never blocks the console; text re-lays out when it arrives
  }
  runApp(const EstateApp());
}

/// The estate console: the platform engineer's view of the estate.
///
/// Reads from your tools; writes only through pull requests.
class EstateApp extends StatefulWidget {
  const EstateApp({super.key});

  @override
  State<EstateApp> createState() => _EstateAppState();
}

class _EstateAppState extends State<EstateApp> {
  String _accent = 'ember';

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Estate console',
      debugShowCheckedModeBanner: false,
      // The live estate's primary is ink; red is kept for failure (the error role).
      theme: estateTheme(primary: EstateTokens.ink),
      home: ConsoleShell(
        accent: _accent,
        onAccent: (name) => setState(() => _accent = name),
      ),
    );
  }
}
