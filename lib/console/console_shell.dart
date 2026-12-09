import 'package:material_ui/material_ui.dart';

import 'console_state.dart';
import 'frame/live_frame.dart';
import 'model/estate_config.dart';
import 'visit/browser.dart' as browser;
import 'visit/visit_frame.dart';
import 'visit/visit_link.dart';

/// The console: the live frame (navigation rail, top app bar, primary and supporting panes)
/// over one [ConsoleState]. Reads from your tools; writes only through pull requests.
class ConsoleShell extends StatefulWidget {
  const ConsoleShell({super.key, this.accent = 'ink', this.onAccent, this.visitApi});

  /// The visitor view's API; null: beside the page (`<base>/api`).
  final String? visitApi;

  /// The board's accent prop; the live frame draws in ink and keeps red for failure.
  final String accent;
  final ValueChanged<String>? onAccent;

  @override
  State<ConsoleShell> createState() => _ConsoleShellState();
}

class _ConsoleShellState extends State<ConsoleShell> {
  ConsoleState? _state;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // where the pane would be a sheet over the drawing, it starts closed
    if (_state != null) return;
    final ConsoleState state = ConsoleState(reducedMotion: MediaQuery.disableAnimationsOf(context))
      ..paneOpen = LiveFrame.supportingWidth(MediaQuery.sizeOf(context).width) > 0;
    _state = state;
    // the visitor view (/visit/, the live résumé's embed): read with the visitor's token, the
    // address followed as the résumé moves it, the token taken out of the address bar once read
    final bool marked = browser.visitorPage();
    final VisitLink link = VisitLink.parse(browser.currentUri(), marked: marked);
    if (link.visitor) {
      // on a phone the whole map fits to width in a third of the screen: a visitor opens on the list
      if (MediaQuery.sizeOf(context).width < 600) state.showAs = ShowAs.list;
      state.connectVisitor(widget.visitApi ?? browser.visitApi());
      _take(state, link);
      state.startVisitReads();
      browser.onFragmentChange((uri) => _take(state, VisitLink.parse(uri, marked: marked)));
      return;
    }
    state.connectLive(EstateConfig.estateUrl);
  }

  void _take(ConsoleState state, VisitLink link) {
    state.applyVisit(link);
    final Uri now = browser.currentUri();
    if (link.token != null) browser.replaceFragment(VisitLink.withoutToken(now.fragment));
  }

  @override
  void dispose() {
    _state?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = _state!;
    return ConsoleScope2(
      state: state,
      child: Scaffold(
        backgroundColor: const Color(0xFFFBFAF7),
        body: ListenableBuilder(listenable: state, builder: (context, _) => state.visitor ? const VisitFrame() : const LiveFrame()),
      ),
    );
  }
}
