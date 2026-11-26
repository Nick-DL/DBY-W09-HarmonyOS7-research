#!/bin/bash
# Compare DBY dts sources in arch tree vs the duplicated copies under scripts/dtc/include-prefixes.
set -u
K=${K:-/var/tmp/matepad11-kernel4-reference}
A=$K/arch/arm64/boot/dts/vendor/qcom/kona/DBY
B=$K/scripts/dtc/include-prefixes/arm64/vendor/qcom/kona/DBY
echo "=== diff -rq DBY arch vs include-prefixes copy ==="
diff -rq "$A" "$B" 2>&1 | head -20
echo "=== also kona/common ==="
diff -rq "$K/arch/arm64/boot/dts/vendor/qcom/kona/common" "$K/scripts/dtc/include-prefixes/arm64/vendor/qcom/kona/common" 2>&1 | head
echo "=== lcdkit generated dts under kernel tree? ==="
find "$K/arch/arm64/boot/dts" -name '*lcdkit*' -o -name 'lcd_kit*' 2>/dev/null | head -10
echo "=== DBY overlay source mtimes/sizes ==="
ls -la "$A"/W09_VD/ "$A"/common/ 2>/dev/null
echo "=== check W09_VD overlay.dts tail (delete-node / additional) ==="
tail -40 "$A"/W09_VD/overlay.dts
