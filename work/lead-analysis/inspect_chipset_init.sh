#!/bin/bash
set -u
A=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/evidence/config-trees
echo "=== vendor-etc-init files ==="
ls "$A/vendor-etc-init" 2>/dev/null | head -40
echo
echo "=== files mentioning chipset_init ==="
grep -r -l 'chipset_init' "$A/vendor-etc-init" 2>/dev/null | head -10
echo
echo "=== content of chipset related cfg ==="
for f in $(grep -r -l 'chipset_init' "$A/vendor-etc-init" 2>/dev/null | head -2); do
  echo "--- $f"
  head -80 "$f"
done
