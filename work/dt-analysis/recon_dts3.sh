#!/bin/bash
# Read-only reconnaissance part 3: how DBY DTS is wired into the build; look at the actual overlay/base files.
set -u
K=${K:-/var/tmp/matepad11-kernel4-reference}
DTS=$K/arch/arm64/boot/dts
Q=$DTS/vendor/qcom
echo "=== any Makefile / mk / bp under kona ==="
find "$Q/kona" -maxdepth 3 \( -name 'Makefile*' -o -name '*.mk' -o -name '*.bp' \) 2>/dev/null | head -40
echo "=== vendor dir top ==="
ls "$DTS/vendor" 2>/dev/null | head -30
echo "=== vendor/Makefile ==="
cat "$DTS/vendor/Makefile" 2>/dev/null
echo "=== grep for DBY anywhere in kernel (excl dts content) ==="
grep -rln "DBY" "$K" --exclude-dir=.git --exclude='*.dts' --exclude='*.dtsi' 2>/dev/null | head -40
echo "=== grep W09_VA / W09_V in tree ==="
grep -rln "W09_V" "$K" --exclude-dir=.git 2>/dev/null | head -40
echo "=== repo git status ==="
git -C "$K" status --short 2>&1 | head -5
git -C "$K" log --oneline -5 2>&1 | head -10
echo "=== W09_VA/overlay.dts ==="
cat "$Q/kona/DBY/W09_VA/overlay.dts"
echo "=== W09_VB/overlay.dts ==="
cat "$Q/kona/DBY/W09_VB/overlay.dts"
echo "=== kona/common/common.dtsi head ==="
head -60 "$Q/kona/common/common.dtsi"
echo "=== DBY/common/huawei_usb.dtsi head ==="
head -30 "$Q/kona/DBY/common/huawei_usb.dtsi"
