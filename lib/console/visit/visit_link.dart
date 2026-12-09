/// The visitor view's address (the live résumé's embed of the estate, served at its `/console/`;
/// the owner's preview at `/visit/`), then
///
/// * in the query: `embed=1` (no console chrome, no tour), and the guided tour's entry
///   `demo=tour&from=resume&return=<url>&step=<id>` (the contract Quantlay and Axis Learning keep);
/// * in the fragment, which never reaches a server or a referrer: the route (`#/estate`,
///   `#/estate?sel=<node>`, `#/since`) and, when the embedder passes one in the page, the visitor's
///   token (`token=…`), joined by `?`/`&` (`#/estate?sel=web&token=…`). The résumé adds its token
///   on its server instead, to every request it forwards, so the browser never holds one.
///
/// The résumé moves the embed by rewriting only the fragment, so the page switches with no reload;
/// a fragment that carries a fresh token renews the visit.
library;

/// What the page shows.
enum VisitRoute {
  /// The map (and a service's sheet when `sel` names one).
  estate,

  /// The "since you left" briefing.
  since,
}

/// The guided tour's entry: `demo=tour`, who sent the visitor (`from`), and where "Back" goes.
class TourEntry {
  const TourEntry({this.from, this.back, this.step});

  /// The sender's words: `resume` → "the résumé"; unknown → none.
  final String? from;

  /// Where the tour's last step sends the visitor; null when the address was not allowed.
  final Uri? back;

  /// The step to start at (an id), when given.
  final String? step;

  static const Set<String> scripts = {'tour'};
  static const Map<String, String> senders = {'resume': 'the résumé'};

  String? get fromWords => senders[from];
}

class VisitLink {
  const VisitLink({this.visitor = false, this.embed = false, this.token, this.route, this.sel, this.tour});

  /// The page is the visitor view (its path is under `/visit/`).
  final bool visitor;
  final bool embed;
  final String? token;

  /// The route the fragment names; null when it names none (the page stays where it is).
  final VisitRoute? route;
  final String? sel;
  final TourEntry? tour;

  /// The origins a tour may send the visitor back to, besides the page's own: the résumé's dev
  /// servers, and whatever the build names (`ESTATE_DEMO_RETURN_ORIGINS`, commas or spaces).
  static const List<String> devOrigins = ['http://localhost:3000'];   // never a WiFi (192.168) address: owner 2026-10-08
  static const String _built = String.fromEnvironment('ESTATE_DEMO_RETURN_ORIGINS');
  static List<String> get returnOrigins => [...devOrigins, ..._built.split(RegExp(r'[,\s]+')).where((o) => o.isNotEmpty)];

  /// Read [uri]: the query (the real one wins over one inside the fragment) and the fragment.
  /// [marked]: the page says it is the visitor view (wherever it is served: the résumé shows it at
  /// /console/); without the mark, a path under /visit/ is one.
  static VisitLink parse(Uri uri, {List<String>? origins, bool marked = false}) {
    final (String path, Map<String, String> frag) = _fragment(uri.fragment);
    final Map<String, String> q = {...frag, ...uri.queryParameters};
    final bool visitor = marked || uri.path == '/visit' || uri.path.startsWith('/visit/');
    final bool embed = q['embed'] == '1' || q['embed'] == 'true';
    final String? token = frag['token']?.trim().isEmpty ?? true ? null : frag['token']!.trim();
    final VisitRoute? route = switch (path) {
      '/estate' || 'estate' => VisitRoute.estate,
      '/since' || 'since' => VisitRoute.since,
      _ => null,
    };
    TourEntry? tour;
    if (!embed && TourEntry.scripts.contains(q['demo'])) {
      tour = TourEntry(from: q['from'], back: _back(q['return'], uri, origins ?? returnOrigins), step: q['step']);
    }
    final String? sel = q['sel']?.trim();
    return VisitLink(visitor: visitor, embed: embed, token: token, route: route, sel: sel == null || sel.isEmpty ? null : sel, tour: tour);
  }

  /// The fragment's route and parameters: `/estate?sel=web&token=t` → (`/estate`, {sel, token});
  /// `token=t` → ('', {token}).
  static (String, Map<String, String>) _fragment(String f) {
    if (f.isEmpty) return ('', const {});
    final int cut = f.indexOf(RegExp(r'[?&]'));
    String path = cut < 0 ? f : f.substring(0, cut);
    String query = cut < 0 ? '' : f.substring(cut + 1);
    if (path.contains('=')) {
      query = query.isEmpty ? path : '$path&$query';
      path = '';
    }
    try {
      return (path, Uri.splitQueryString(query));
    } catch (_) {
      return (path, const {});
    }
  }

  /// `return`, kept only when it is http(s) with a host and its origin is the page's own or an
  /// allowed one: never an open redirect.
  static Uri? _back(String? raw, Uri page, List<String> origins) {
    if (raw == null || raw.isEmpty) return null;
    final Uri? back = Uri.tryParse(raw);
    if (back == null || !(back.isScheme('http') || back.isScheme('https')) || back.host.isEmpty) return null;
    final bool own = page.hasScheme && page.host.isNotEmpty && back.origin == page.origin;
    return own || origins.contains(back.origin) ? back : null;
  }

  /// The fragment without the token: what the address bar keeps once the token is read.
  static String withoutToken(String fragment) {
    final (String path, Map<String, String> q) = _fragment(fragment);
    final Map<String, String> rest = {for (final e in q.entries) if (e.key != 'token') e.key: e.value};
    if (rest.isEmpty) return path;
    final String query = Uri(queryParameters: rest).query;
    return path.isEmpty ? query : '$path?$query';
  }
}
