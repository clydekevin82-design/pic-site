#!/bin/bash
# Pic Site build step. Run it with:  bash build-photos.sh
#
#   signed/         full-size copies of your originals with your mark burned
#                   into the bottom-right corner (what the lightbox opens)
#   thumbs/         web-sized copies of the signed photos (what the page shows)
#   index.html      journal entries regenerated from journal.txt (new photos get a stub)
#   signature.png   white-on-transparent version of your signature for the pages
#   favicon.png     browser tab icon
#
# Your original photos (any .jpg / .jpeg in this folder) and your SVGs are never modified.
set -e
cd "$(dirname "$0")"

# Which of your marks goes where. Swap the filenames to change it.
PHOTO_MARK="SignatureSymbolic.svg"   # burned into the corner of every photo
SITE_MARK="SignatureFull.svg"        # header + footer of the pages
ICON_MARK="SignatureSymbolic.svg"    # browser tab icon

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# Pulls the image out of an Inkscape SVG, then turns black ink on white into
# white ink on a transparent background, trimmed tight.
#   prep_mark <svg> <output.png> <max-size-px>
prep_mark() {
  rm -f "$TMP/raw.png"
  tr -d '\n' < "$1" | grep -o 'base64,[^"]*' | head -1 \
    | sed 's/^base64,//; s/&#10;//g; s/ //g' | base64 -d > "$TMP/raw.png" 2>/dev/null || true
  if [ ! -s "$TMP/raw.png" ]; then
    echo "Couldn't read an embedded image from $1"
    exit 1
  fi
  convert "$TMP/raw.png" -background white -alpha remove -alpha off \
    -colorspace Gray -negate -alpha copy -fill white -colorize 100 \
    -trim +repage -resize "${3}x${3}>" -strip "$2"
}

# --- 1. prepare the marks ---
prep_mark "$PHOTO_MARK" "$TMP/photo_mark.png" 1200
prep_mark "$SITE_MARK" signature.png 900
prep_mark "$ICON_MARK" "$TMP/icon_mark.png" 600
echo "made signature.png"

# favicon: the mark on the site's dark background
convert -size 256x256 xc:'#0f0f11' \( "$TMP/icon_mark.png" -resize 190x190 \) \
  -gravity center -composite -depth 8 favicon.png
echo "made favicon.png"

# --- 2. burn the mark onto every photo, then make thumbnails ---
mkdir -p signed thumbs
shopt -s nullglob nocaseglob   # any .jpg / .jpeg / .JPG in this folder, whatever it's named
for f in *.jpg *.jpeg; do

  read -r w h <<< "$(convert "$f" -auto-orient -format '%w %h' info:)"
  if [ "$w" -lt "$h" ]; then short=$w; else short=$h; fi
  mark_h=$(( short * 14 / 100 ))   # mark is 14% of the short edge
  margin=$(( short * 3 / 100 ))    # 3% in from the corner

  convert "$f" -auto-orient \
    \( "$TMP/photo_mark.png" -resize "x${mark_h}" \
       \( +clone -background black -shadow 80x4+0+0 \) +swap -background none -layers merge +repage \) \
    -gravity southeast -geometry "+${margin}+${margin}" -composite \
    -quality 92 "signed/$f"

  convert "signed/$f" -resize '1400x1400>' -quality 82 -strip "thumbs/${f%.*}.jpg"
  echo "done: $f"
done

# --- 3. add / refresh the journal entries on the page (from journal.txt) ---
if command -v python3 >/dev/null 2>&1; then
  python3 build-journal.py
else
  echo "python3 not found, so index.html wasn't updated. Install it with: sudo apt install python3"
fi

# --- 4. share the mark + favicon with the homepage repo, if it's next door ---
HOMEDOCS="../materials-2025"
if [ -d "$HOMEDOCS" ]; then
  cp signature.png favicon.png "$HOMEDOCS/"
  echo "copied signature.png and favicon.png to the homepage"
fi

echo
echo "All done. Open index.html to check it, then commit."
