#!/bin/bash
# Dump compiled overlay dts and inspect fragments lacking target.
set -u
DTC=/var/tmp/matepad11-dt-build/scripts/dtc/dtc
B=/var/tmp/matepad11-dt-build/dtb
O=/var/tmp/matepad11-dt-build/inspect
mkdir -p "$O"
$DTC -I dtb -O dts -o "$O/DBY_W09_VD_overlay.dts" "$B/DBY_W09_VD_overlay.dtbo" 2>"$O/dtc.err" || true
$DTC -I dtb -O dts -o "$O/entry02.dts" /mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/dt-analysis/extracted/dtbo/entry02.dtb 2>>"$O/dtc.err" || true
echo "=== compiled overlay fragment count / no-target fragments ==="
grep -c "fragment@" "$O/DBY_W09_VD_overlay.dts"
awk '/^\t\tfragment@/{f=$1} /target/{print f, $0}' "$O/DBY_W09_VD_overlay.dts" | head -20
echo "=== tail of compiled overlay dts (after last regular fragment) ==="
grep -n "fragment@" "$O/DBY_W09_VD_overlay.dts" | tail -5
sed -n '/fragment@144 /,$p' "$O/DBY_W09_VD_overlay.dts" | head -120
echo "=== shipped overlay: fragments 140-143 ==="
sed -n '/fragment@140 /,$p' "$O/entry02.dts" | head -60
