#!/bin/bash
# Read-only reconnaissance of DBY-W09 device-tree layout in the reference kernel tree.
set -eu
K=${K:-/var/tmp/matepad11-kernel4-reference}
DTS=$K/arch/arm64/boot/dts
echo "=== kernel version ==="
head -5 "$K/Makefile"
echo "=== qcom dir (top) ==="
ls "$DTS/vendor/qcom" 2>/dev/null | head -80
echo "=== kona dir ==="
ls "$DTS/vendor/qcom/kona" 2>&1 || true
echo "=== search DBY/W09 dirs anywhere under dts ==="
find "$DTS" -type d \( -iname '*dby*' -o -iname '*w09*' \) 2>/dev/null
echo "=== search DBY/W09 files anywhere under dts ==="
find "$DTS" -type f \( -iname '*dby*' -o -iname '*w09*' \) 2>/dev/null | head -120
echo "=== dts Makefile files at top of dts ==="
ls "$DTS"/Makefile* 2>/dev/null
echo "=== greps of DBY in Makefiles under dts ==="
grep -rn "DBY" "$DTS" --include='Makefile*' 2>/dev/null | head -80
echo "=== vendor/qcom Makefile.dtbo_list / Makefile.dtbo_dep ==="
for f in "$DTS"/vendor/qcom/Makefile.dtbo_list "$DTS"/vendor/qcom/Makefile.dtbo_dep; do
  if [ -f "$f" ]; then echo "--- $f ---"; head -50 "$f"; fi
done
echo "=== grep dtbo_list/dtbo_dep references ==="
grep -rn "dtbo_list\|dtbo_dep" "$DTS" --include='Makefile*' 2>/dev/null | head -20
