Fallback glyphs for the console, served beside the page (web/flutter_bootstrap.js sets `fontFallbackBaseUrl`
to this directory) instead of fonts.gstatic.com. The path below it mirrors the engine's request exactly.

- `notosanssymbols2/v24/I_uyMoGduATTei9eI8daxVHDyfisHr71-vrgfE71.woff2`: Noto Sans Symbols 2, the only
  fallback the console asks for (measured on every destination and the visitor tour, 2026-10-06).
  Copyright 2022 The Noto Project Authors; SIL Open Font License 1.1 (OFL.txt).

If a Flutter upgrade asks for a different file (the console then draws that glyph blank), copy the file the
engine requests to the same relative path here.
