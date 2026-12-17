#!/bin/bash
# Pic Site build step. Run it with:  bash build-photos.sh
#
#   signed/       full-size copies of your originals with your signature burned
#                 into the bottom-right corner (this is what the lightbox opens)
#   thumbs/       web-sized copies of the signed photos (what the page shows)
#   favicon.svg   tab icon made from signature.svg
#
# Your original IMG_*.JPG files are never modified.
set -e
cd "$(dirname "$0")"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# --- 1. render the signature to a PNG (needs an SVG renderer) ---
if command -v rsvg-convert >/dev/null 2>&1; then
  rsvg-convert -h 1200 signature.svg -o "$TMP/sig_raw.png"
elif command -v inkscape >/dev/null 2>&1; then
  inkscape signature.svg --export-type=png --export-height=1200 --export-filename="$TMP/sig_raw.png" >/dev/null 2>&1
else
  convert -background none -density 300 signature.svg -resize x1200 "$TMP/sig_raw.png" 2>/dev/null || true
fi

if [ ! -s "$TMP/sig_raw.png" ]; then
  echo "Couldn't render signature.svg. Install an SVG renderer, then run this again:"
  echo "  sudo apt install librsvg2-bin"
  exit 1
fi

# make it pure white (keeps the transparency)
convert "$TMP/sig_raw.png" -fill white -colorize 100 "$TMP/sig.png"

# --- 2. burn it onto every photo, then make thumbnails ---
mkdir -p signed thumbs
for f in IMG_*.JPG; do
  [ -e "$f" ] || continue

  read -r w h <<< "$(convert "$f" -auto-orient -format '%w %h' info:)"
  if [ "$w" -lt "$h" ]; then short=$w; else short=$h; fi
  sig_h=$(( short * 12 / 100 ))   # signature is 12% of the short edge
  margin=$(( short * 3 / 100 ))   # 3% in from the corner

  convert "$f" -auto-orient \
    \( "$TMP/sig.png" -resize "x${sig_h}" -channel A -evaluate multiply 0.9 +channel \
       \( +clone -background black -shadow 70x3+0+0 \) +swap -background none -layers merge +repage \) \
    -gravity southeast -geometry "+${margin}+${margin}" -composite \
    -quality 92 "signed/$f"

  convert "signed/$f" -resize '1400x1400>' -quality 82 -strip "thumbs/${f%.*}.jpg"
  echo "done: $f"
done

# --- 3. favicon: signature on the site's dark background ---
sed 's|<path|<rect x="70" y="34" width="1325" height="1417" fill="#0f0f11"/><path|' signature.svg > favicon.svg
echo "made favicon.svg"

# --- 4. share the signature + favicon with the homepage repo, if it's next door ---
HOMEDOCS="../materials-2025/docs"
if [ -d "$HOMEDOCS" ]; then
  cp signature.svg favicon.svg "$HOMEDOCS/"
  echo "copied signature.svg and favicon.svg to the homepage"
fi

echo
echo "All done. Open index.html to check it, then commit."
