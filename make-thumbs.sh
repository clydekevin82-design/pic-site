#!/bin/sh
# Makes web-sized thumbnails of every IMG_*.JPG into ./thumbs/
# The originals are untouched and still open full-size when you click a photo.
# Needs ImageMagick (you already used `convert`).
cd "$(dirname "$0")" || exit 1
mkdir -p thumbs
for f in IMG_*.JPG; do
  [ -e "$f" ] || continue
  convert "$f" -auto-orient -resize '1400x1400>' -quality 82 -strip "thumbs/${f%.*}.jpg"
  echo "thumbs/${f%.*}.jpg"
done
