#!/bin/bash
set -u
A=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/evidence/config-trees
echo "=== vendor-etc-init files containing plugin field ==="
grep -r -l '"plugin"' "$A/vendor-etc-init" 2>/dev/null | head -10
echo "=== sample plugin job ==="
for f in $(grep -r -l '"plugin"' "$A/vendor-etc-init" 2>/dev/null | head -2); do
  echo "--- $f"
  grep -B4 -A10 '"plugin"' "$f" | head -30
done
