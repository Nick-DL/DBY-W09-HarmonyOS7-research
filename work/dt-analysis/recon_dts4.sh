#!/bin/bash
# Read-only reconnaissance part 4: dtbo build rules, dtc availability, existing build artifacts.
set -u
K=${K:-/var/tmp/matepad11-kernel4-reference}
echo "=== grep dtbo build machinery ==="
grep -rn "dtbo-y\|dtbo-\$\|dtbo_list\|dtbo_dep\|dtbo.img" "$K/Makefile" "$K/scripts" "$K/AndroidKernel.mk" "$K/Kbuild" 2>/dev/null | grep -v Binary | head -60
echo "=== find files with dtbo in name ==="
find "$K" -name '*dtbo*' -not -path '*/.git/*' 2>/dev/null | head -40
echo "=== scripts/dtc/include-prefixes/dby symlink ==="
ls -la "$K/scripts/dtc/include-prefixes/arm64/vendor/qcom/kona/DBY" 2>/dev/null
ls -la "$K/scripts/dtc/include-prefixes/arm64/vendor/qcom/kona" 2>/dev/null
echo "=== scripts/dtc built? ==="
ls -la "$K/scripts/dtc/dtc" 2>/dev/null || echo "no in-tree dtc"
echo "=== compilecheck O dir top ==="
ls /var/tmp/matepad11-kernel4-compilecheck 2>/dev/null | head -30
echo "=== compilecheck dtc/dtb artifacts ==="
find /var/tmp/matepad11-kernel4-compilecheck -name 'dtc' -o -name '*.dtb' -o -name '*.dtbo' 2>/dev/null | head -20
echo "=== compilecheck .config dt options ==="
grep -E "CONFIG_(ARCH_KONA|BUILD_ARM64_DT_OVERLAY|BUILD_ARM64_APPENDED_DTB)" /var/tmp/matepad11-kernel4-compilecheck/.config 2>/dev/null || echo "no .config"
echo "=== build O dir dt options ==="
grep -E "CONFIG_(ARCH_KONA|BUILD_ARM64_DT_OVERLAY|BUILD_ARM64_APPENDED_DTB)" /var/tmp/matepad11-kernel4-build/.config 2>/dev/null || echo "no .config in build dir"
echo "=== scripts/Makefile.lib dtbo rules ==="
grep -n "dtbo\|dtb" "$K/scripts/Makefile.lib" | head -40
echo "=== top-level dtbs targets ==="
grep -n "dtbs\|dtbo" "$K/Makefile" | head -40
