#!/bin/bash
set -u
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
echo "=== graphics-line-ds9x dirs ==="
for d in "$D"/outputs/graphics-line-ds9*; do echo "-- $d"; ls -la "$d" | head -15; done
echo
echo "=== ROUND38 report (utf8) ==="
iconv -f gb18030 -t utf-8 "$D/outputs/reports/H7-ROUND38-20261108-2345.md" 2>/dev/null | head -120
echo
echo "=== ROUND40 report (utf8) ==="
iconv -f gb18030 -t utf-8 "$D/outputs/reports/H7-ROUND40-20261108-2356.md" 2>/dev/null | head -160
