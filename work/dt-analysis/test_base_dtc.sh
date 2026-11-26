#!/bin/bash
# Which dtc reproduces the shipped DTs? test base DTB byte-identity with system dtc 1.7.2.
set -u
OUT=/var/tmp/matepad11-dt-build
T=$OUT/test
mkdir -p "$T"
echo "=== base kona-v2.1: kernel dtc 1.4.6 vs shipped ==="
sha256sum "$OUT"/dtb/kona-v2.1.dtb /mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/dt-analysis/extracted/boot/appended_fdt0.dtb
echo "=== base kona-v2.1: system dtc 1.7.2 -@ ==="
dtc -I dts -O dtb -@ -b 0 -o "$T/kona-v2.1_sys.dtb" "$OUT/pre/kona-v2.1.dtb.pre.tmp" 2>"$T/kona_sys.err" && echo OK || tail -3 "$T/kona_sys.err"
sha256sum "$T/kona-v2.1_sys.dtb"
echo "=== base kona (v1): system dtc ==="
dtc -I dts -O dtb -@ -b 0 -o "$T/kona_sys.dtb" "$OUT/pre/kona.dtb.pre.tmp" 2>/dev/null && sha256sum "$T/kona_sys.dtb"
echo "=== base kona-v2: system dtc ==="
dtc -I dts -O dtb -@ -b 0 -o "$T/kona-v2_sys.dtb" "$OUT/pre/kona-v2.dtb.pre.tmp" 2>/dev/null && sha256sum "$T/kona-v2_sys.dtb"
echo "=== shipped base hashes ==="
sha256sum /mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/dt-analysis/extracted/boot/appended_fdt*.dtb
