#!/bin/bash
# Read-only recon 6: exact kbuild dtc/cpp flags, kona base dts candidates, mp_data FDT decode.
set -u
K=${K:-/var/tmp/matepad11-kernel4-reference}
Q=$K/arch/arm64/boot/dts/vendor/qcom
echo "=== dtc_cpp_flags / DTC_INCLUDE in Makefile.lib ==="
grep -n -A8 "dtc_cpp_flags" "$K/scripts/Makefile.lib" | head -30
echo "=== DTC_INCLUDE / DTC_FLAGS defs ==="
grep -n "DTC_INCLUDE\|DTC_FLAGS\b\|DTC_EXT" "$K/scripts/Makefile.lib" | head -20
echo "=== kona base dts candidates ==="
ls "$Q"/kona.dts "$Q"/kona-v2.dts "$Q"/kona-v2.1.dts "$Q"/kona-qrd.dtsi "$Q"/kona.dtsi 2>&1
echo "=== model strings for kona vX SoC ==="
grep -rn "model = \"Qualcomm Technologies, Inc. kona" "$Q"/*.dts "$Q"/kona/*.dts 2>/dev/null | head -12
echo "=== qcom,msm-id values ==="
grep -rn "qcom,msm-id" "$Q"/*.dts "$Q"/kona/*.dts 2>/dev/null | head -20
echo "=== kona-mtp.dts includes ==="
head -20 "$Q"/kona-mtp.dts 2>/dev/null
echo "=== does vendor/qcom/Makefile reference kona DTBs? ==="
grep -n "kona" "$Q"/Makefile | head -10
echo "=== W09_VD overlay.dts includes and lcd panel ==="
sed -n '1,40p' "$Q"/kona/DBY/W09_VD/overlay.dts
echo "=== W09_VD rootparam / board id ==="
grep -n "board-id\|board_name\|boardid\|hardware_version" "$Q"/kona/DBY/W09_VD/overlay.dts
echo "=== huawei_tp.dtsi st_fts pinctrl-1 ==="
grep -n "st_fts\|pinctrl-1" "$Q"/kona/DBY/W09_VA/huawei_tp.dtsi | head
echo "=== live st_fts pinctrl in live.dts (if copied) ==="
grep -n -A12 "st_fts@49" /mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/dt-analysis/live.dts | sed -n '1,40p'
