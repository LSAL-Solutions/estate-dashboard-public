import 'dart:js_interop';

import 'package:flutter_web_plugins/url_strategy.dart' show setUrlStrategy;
import 'package:web/web.dart' as web;

/// The visitor view owns its fragment (`#/estate`, `#/since`, the token): Flutter's own URL
/// handling is turned off so it neither reads the fragment as a route nor rewrites it. Call before
/// runApp.
void ownTheAddress() => setUrlStrategy(null);

/// The page is the visitor view: nginx marks it (`<meta name="estate-mode" content="visitor">`)
/// wherever it is served (the owner's preview at /visit/, the résumé's /console/).
bool visitorPage() => web.document.querySelector('meta[name="estate-mode"]')?.getAttribute('content') == 'visitor';

/// The visitor API, beside the page (`<base>/api`): /visit/api, or the résumé's /console/api.
String visitApi() => Uri.parse(web.document.baseURI).resolve('api').toString();

/// The address now.
Uri currentUri() => Uri.parse(web.window.location.href);

/// Rewrite the fragment in place (no reload, no history entry): the token leaves the address bar.
void replaceFragment(String fragment) {
  final Uri now = currentUri();
  final String url = now.replace(fragment: fragment.isEmpty ? null : fragment).toString();
  web.window.history.replaceState(null, '', fragment.isEmpty ? url.replaceFirst(RegExp(r'#$'), '') : url);
}

/// Call [listener] whenever the fragment changes (the résumé moving the embed).
void onFragmentChange(void Function(Uri) listener) {
  web.window.addEventListener('hashchange', ((web.Event _) => listener(currentUri())).toJS);
}

/// Leave for [url] in this tab (the tour's "Back to the résumé").
void leave(Uri url) => web.window.location.assign(url.toString());

// The test hooks exist only off the web.
bool markedVisitor = false;
Uri? leftFor;
void moveFragment(String fragment) {}
void resetBrowser([Uri? to]) {}
