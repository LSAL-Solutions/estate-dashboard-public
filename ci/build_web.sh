#!/usr/bin/env bash
# The console's release build, as CI runs it (.github/workflows/console.yml): same-origin /api for the
# ops service, everything the page draws served with it (no CDN), then the content-addressed app script (house caching ruling): the bootstrap, which
# nginx serves no-store, names main.dart.js by its digest, so no browser or edge cache can hand an
# old build to a new page. The image is built from build/web by buildkitd in CI, never by hand.
set -euo pipefail
cd "$(dirname "$0")/.."
# --no-web-resources-cdn: CanvasKit ships in the build instead of coming from www.gstatic.com (the visitor
# view, served on the résumé's origin, asks nothing of anyone else; web/flutter_bootstrap.js does the same
# for fallback fonts)
# DEMO_EMBED_ORIGINS (the repository variable, the same one Quantlay and Axis Learning read): the pages a guided
# tour may send the visitor back to, e.g. the live résumé (lib/console/visit/visit_link.dart returnOrigins)
flutter build web --release --no-tree-shake-icons --no-web-resources-cdn --dart-define=QUANTLAY_ESTATE_URL=/api \
  --dart-define=ESTATE_DEMO_RETURN_ORIGINS="${DEMO_EMBED_ORIGINS:-}"
test -f build/web/canvaskit/canvaskit.wasm || { echo "CanvasKit is not in the build" >&2; exit 1; }
grep -q 'fontFallbackBaseUrl: "fonts/fallback/"' build/web/flutter_bootstrap.js || { echo "flutter_bootstrap.js lost its local font fallback" >&2; exit 1; }
sum=$(sha256sum build/web/main.dart.js | cut -c1-12)
python3 - "$sum" <<'PY'
import pathlib, sys
p = pathlib.Path("build/web/flutter_bootstrap.js"); s = p.read_text()
assert '"mainJsPath":"main.dart.js"' in s, "flutter_bootstrap.js layout changed: mainJsPath not found"
p.write_text(s.replace('"mainJsPath":"main.dart.js"', '"mainJsPath":"main.dart.js?v=' + sys.argv[1] + '"'))
PY
echo "main.dart.js stamped v=$sum"
