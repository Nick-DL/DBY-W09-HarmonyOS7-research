#!/bin/bash
# Read-only reconnaissance part 5: read Huawei dtbo kbuild rules.
set -u
K=${K:-/var/tmp/matepad11-kernel4-reference}
echo "=== scripts/Makefile.dtbo ==="
cat "$K/scripts/Makefile.dtbo"
echo "=== scripts/Makefile.build lines 40-100 ==="
sed -n '40,100p' "$K/scripts/Makefile.build"
echo "=== scripts/Makefile.lib lines 40-90 (DTB_LIST) ==="
sed -n '40,95p' "$K/scripts/Makefile.lib"
echo "=== scripts/Makefile.lib lines 270-340 (dtc rules) ==="
sed -n '270,340p' "$K/scripts/Makefile.lib"
echo "=== include-prefixes dby real? ==="
ls -la "$K/scripts/dtc/include-prefixes/arm64/vendor/qcom/kona/DBY/W09_VA" | head
echo "=== top Makefile 1410-1470 ==="
sed -n '1410,1470p' "$K/Makefile"
