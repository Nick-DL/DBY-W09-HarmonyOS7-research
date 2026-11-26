#!/bin/bash
# Final probes: MP_DATA FDT content, rtic-id references in source, live rootparam decode helper.
set -u
K=/var/tmp/matepad11-kernel4-reference
EXT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/dt-analysis/extracted
echo "=== MP_DATA sentinel FDT as dts ==="
dtc -I dtb -O dts "$EXT/boot/appended_fdt3.dtb" 2>/dev/null | head -40
echo "=== grep rtic / MP_DATA in kernel source ==="
grep -rn "rtic" "$K" --include='*.c' --include='*.h' --include='*.dts*' 2>/dev/null | head -10
grep -rln "MP_DATA" "$K" --exclude-dir=.git 2>/dev/null | head -10
echo "=== dtbo entry0 top-level dts (first 30 lines) ==="
dtc -I dtb -O dts "$EXT/dtbo/entry02.dtb" 2>/dev/null | head -25
echo "=== live.dts rootparam ==="
grep -n -A10 "rootparam {" /mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/dt-analysis/live.dts | head -20
echo "=== live.dts chosen ==="
grep -n -A8 "chosen {" /mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/dt-analysis/live.dts | head -14
echo "=== live.dts lcd panel node ==="
grep -n -A25 "huawei_lcd_panel {" /mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/dt-analysis/live.dts | head -30
echo "=== live.dts sde_dsi default panel ==="
grep -n "dsi-default-panel" /mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/dt-analysis/live.dts | head -3
