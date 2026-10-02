#!/usr/bin/env bash
# Renders the Android launcher icons and the web icons from
# frontend/assets/branding/seldon-icon-<theme>.svg, the favicon from the bolder
# seldon-favicon-<theme>.svg. Needs rsvg-convert and ImageMagick.
set -euo pipefail

theme=${1:-dark}
repo_root=$(cd -- "$(dirname -- "$0")/.." && pwd)
frontend=$repo_root/frontend
source_svg=$frontend/assets/branding/seldon-icon-$theme.svg
favicon_svg=$frontend/assets/branding/seldon-favicon-$theme.svg
res=$frontend/android/app/src/main/res
web=$frontend/web
workdir=$(mktemp -d)
trap 'rm -rf "$workdir"' EXIT

background=$(grep -oP '<rect [^>]*fill="\K#[0-9a-fA-F]{6}' "$source_svg")

# Adaptive icon foreground: transparent, symbol well inside the 66dp safe circle of 108dp.
sed -e '/<rect /d' -e 's/scale(1.6)/scale(1.1)/' "$source_svg" > "$workdir/foreground.svg"
# Maskable web icon: full-bleed square, symbol inside the 80% safe circle.
sed -e 's/ rx="250"//' -e 's/scale(1.6)/scale(1.45)/' "$source_svg" > "$workdir/maskable.svg"

render() { rsvg-convert -w "$2" -h "$2" "$1" -o "$3"; }

for density in mdpi:1 hdpi:1.5 xhdpi:2 xxhdpi:3 xxxhdpi:4; do
  name=${density%:*}
  factor=${density#*:}
  dir=$res/mipmap-$name
  mkdir -p "$dir"
  render "$source_svg" "$(awk "BEGIN{print 48*$factor}")" "$dir/ic_launcher.png"
  render "$workdir/foreground.svg" "$(awk "BEGIN{print 108*$factor}")" "$dir/ic_launcher_foreground.png"
  magick "$dir/ic_launcher_foreground.png" -fill white -colorize 100 -define png:exclude-chunks=date,time "$dir/ic_launcher_monochrome.png"
done

mkdir -p "$res/mipmap-anydpi-v26" "$res/values"
cat > "$res/mipmap-anydpi-v26/ic_launcher.xml" <<'EOF'
<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background" />
    <foreground android:drawable="@mipmap/ic_launcher_foreground" />
    <monochrome android:drawable="@mipmap/ic_launcher_monochrome" />
</adaptive-icon>
EOF
cat > "$res/values/ic_launcher_background.xml" <<EOF
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="ic_launcher_background">$background</color>
</resources>
EOF

cp "$favicon_svg" "$web/favicon.svg"
render "$favicon_svg" 32 "$web/favicon.png"
render "$source_svg" 192 "$web/icons/Icon-192.png"
render "$source_svg" 512 "$web/icons/Icon-512.png"
render "$workdir/maskable.svg" 192 "$web/icons/Icon-maskable-192.png"
render "$workdir/maskable.svg" 512 "$web/icons/Icon-maskable-512.png"
sed -i -E "s/(\"(background|theme)_color\": )\"#[0-9a-fA-F]{6}\"/\1\"$background\"/" "$web/manifest.json"
sed -i -E "s/(<body style=\"margin: 0; background: )#[0-9a-fA-F]{6}/\1$background/" "$web/index.html"
