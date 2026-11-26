#!/bin/bash
set -u
SYS=/var/tmp/w10sys/system
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/oobe-ui
HAP="$SYS/app/HwStartupGuide/HwStartupGuide.hap"
X="$OUT/extract/HwStartupGuide/full"
rm -rf "$X"; mkdir -p "$X"
unzip -o -q "$HAP" -d "$X"

echo "=== top-level structure ==="
find "$X" -maxdepth 2 -type d | sed "s#$X/##" | sort | head -40
echo
echo "=== file type counts ==="
for ext in png webp jpg jpeg svg gif json abc so ttf otf bin idx; do
  c=$(find "$X" -iname "*.$ext" | wc -l)
  [ "$c" -gt 0 ] && echo "$ext: $c"
done
echo
echo "=== pages profile ==="
find "$X" -path '*profile*' -type f | sed "s#$X/##" | head -40
for f in $(find "$X" -name 'main_pages.json' -o -name '*pages*.json' | head -5); do
  echo "--- ${f#$X/}"
  head -c 3000 "$f"; echo
done
echo
echo "=== rawfile contents ==="
find "$X/rawfile" -type f 2>/dev/null | sed "s#$X/##" | head -60
echo
echo "=== media/assets inventory (images) ==="
find "$X" -type f \( -iname '*.png' -o -iname '*.webp' -o -iname '*.jpg' -o -iname '*.svg' \) | sed "s#$X/##" | sort | head -120
echo
echo "=== fonts ==="
find "$X" -type f \( -iname '*.ttf' -o -iname '*.otf' \) | sed "s#$X/##" | head -20
echo
echo "=== resources.index size / index files ==="
ls -la "$X"/resources.index "$X"/ets/modules.abc 2>/dev/null
find "$X" -name '*.index' -o -name '*.idx' | head -10
