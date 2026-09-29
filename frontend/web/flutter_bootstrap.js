{{flutter_js}}
{{flutter_build_config}}

_flutter.loader.load({
  config: {
    // Flutter would fetch fonts for missing glyphs (e.g. emoji) from
    // fonts.gstatic.com, sending every visitor's IP to Google.
    fontFallbackBaseUrl: "fonts/fallback/",
  },
});
