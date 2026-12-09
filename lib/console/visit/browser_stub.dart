/// The browser calls off the web: the address is what a test sets.
Uri browserUri = Uri.base;
final List<void Function(Uri)> _listeners = [];

/// Off the web there is no URL handling to turn off.
void ownTheAddress() {}

/// What a test sets in place of nginx's `<meta name="estate-mode" content="visitor">`.
bool markedVisitor = false;

/// Off the web: the page is the visitor view when a test marks it, or its path is under /visit/.
bool visitorPage() => markedVisitor || browserUri.path == '/visit' || browserUri.path.startsWith('/visit/');

/// The visitor API beside the page.
String visitApi() => '/visit/api';

/// The address now.
Uri currentUri() => browserUri;

/// Rewrite the fragment in place (no reload, no history entry).
void replaceFragment(String fragment) => browserUri = browserUri.replace(fragment: fragment);

/// Call [listener] whenever the fragment changes (the résumé moving the embed).
void onFragmentChange(void Function(Uri) listener) => _listeners.add(listener);

/// What a test does in place of the résumé: move the fragment and tell the listeners.
void moveFragment(String fragment) {
  browserUri = browserUri.replace(fragment: fragment);
  for (final l in List.of(_listeners)) {
    l(browserUri);
  }
}

/// Where [leave] last sent the page (tests read it).
Uri? leftFor;

/// Leave for [url] in this tab.
void leave(Uri url) => leftFor = url;

void resetBrowser([Uri? to]) {
  browserUri = to ?? Uri.base;
  markedVisitor = false;
  _listeners.clear();
  leftFor = null;
}
