{{flutter_js}}
{{flutter_build_config}}

// Everything the console draws comes from where it is served (the owner's estate.quantlay.world, the
// visitor view at /visit/, the résumé's /console/): CanvasKit is in the build (--no-web-resources-cdn,
// ci/build_web.sh), and a glyph the bundled faces lack comes from fonts/fallback/ beside the page (Noto Sans
// Symbols 2, the only fallback the console uses), never from fonts.gstatic.com. A glyph none of them has
// draws blank rather than asking Google.
_flutter.loader.load({
  serviceWorkerSettings: {
    serviceWorkerVersion: {{flutter_service_worker_version}},
  },
  config: {
    fontFallbackBaseUrl: "fonts/fallback/",
  },
});
