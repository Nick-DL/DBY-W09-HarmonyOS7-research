#!/bin/bash
set -u
A=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/evidence/config-trees
echo "=== system-etc-hdfconfig ==="
find "$A/system-etc-hdfconfig" -type f 2>/dev/null | head -40
echo
echo "=== vendor-etc-hdfconfig ==="
find "$A/vendor-etc-hdfconfig" -type f 2>/dev/null | head -40
echo
echo "=== grep watchdog in hdfconfigs ==="
grep -r -l 'watchdog' "$A/system-etc-hdfconfig" "$A/vendor-etc-hdfconfig" 2>/dev/null | head -10
echo
echo "=== sample content ==="
f=$(find "$A/vendor-etc-hdfconfig" -type f 2>/dev/null | head -1)
echo "--- $f"
head -60 "$f" 2>/dev/null
