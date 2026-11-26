#!/bin/bash
# Read-only reconnaissance part 2: DBY tree files, qcom/dts Makefiles, dtbo list machinery.
set -u
K=${K:-/var/tmp/matepad11-kernel4-reference}
DTS=$K/arch/arm64/boot/dts
Q=$DTS/vendor/qcom
echo "=== DBY tree files (maxdepth 2) ==="
find "$Q/kona/DBY" -maxdepth 2 -type f | sort
echo "=== DBY dir sizes ==="
du -s "$Q/kona/DBY"/* 2>/dev/null
echo "=== kona/common top ==="
ls "$Q/kona/common" 2>/dev/null | head -60
echo "=== vendor/qcom/Makefile ==="
cat "$Q/Makefile"
echo "=== find Makefile.dtbo_list / Makefile.dtbo_dep in kernel tree ==="
find "$K" \( -name 'Makefile.dtbo_list' -o -name 'Makefile.dtbo_dep' \) -not -path '*/.git/*' 2>/dev/null | head -20
echo "=== arch/arm64/boot/dts/Makefile ==="
cat "$DTS/Makefile"
echo "=== scripts referencing dtbo_list ==="
grep -rn "dtbo_list" "$K/arch/arm64" --include='*.mk' --include='Makefile*' --include='*.sh' 2>/dev/null | head -20
