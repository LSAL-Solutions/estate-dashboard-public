/// The page's address in the browser, for the visitor view: read it, rewrite it without a reload
/// (the token comes out of the address bar once read), hear the résumé move the fragment, and
/// leave for the résumé. On the VM (tests) it is a stand-in with the same calls.
library;

export 'browser_stub.dart' if (dart.library.js_interop) 'browser_web.dart';
