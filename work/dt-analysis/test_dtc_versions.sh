#!/bin/bash
# Test whether dtc version explains the 76 root-target fragments (220 vs 144).
set -u
K=/var/tmp/matepad11-kernel4-reference
OUT=/var/tmp/matepad11-dt-build
T=$OUT/test
mkdir -p "$T"
PRE=$OUT/pre/DBY_W09_VD_overlay.dtbo.pre.tmp
ls -la "$PRE"
KDTC=$OUT/scripts/dtc/dtc
echo "kernel dtc version: $($KDTC --version)"
echo "system dtc version: $(dtc --version)"
echo "--- compile with system dtc -@ ---"
dtc -I dts -O dtb -@ -b 0 -o "$T/vd_sysdtc.dtbo" "$PRE" 2>"$T/sys.err" && echo OK || tail -3 "$T/sys.err"
echo "--- compile with system dtc no -@ ---"
dtc -I dts -O dtb -b 0 -o "$T/vd_sysdtc_noat.dtbo" "$PRE" 2>"$T/sys2.err" && echo OK || tail -3 "$T/sys2.err"
ls -la "$T"/*.dtbo 2>/dev/null
echo "--- fragment counts (dtc -I dtb -O dts | grep -c fragment@) ---"
for f in "$T"/vd_sysdtc.dtbo "$T"/vd_sysdtc_noat.dtbo "$OUT"/dtb/DBY_W09_VD_overlay_noat.dtbo "$OUT"/dtb/DBY_W09_VD_overlay.dtbo /mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/dt-analysis/extracted/dtbo/entry02.dtb; do
  n=$(dtc -I dtb -O dts "$f" 2>/dev/null | grep -c 'fragment@')
  echo "$(basename "$f"): $(stat -c%s "$f") bytes, fragments=$n"
done
echo "--- compile W09_VD with kernel dtc no -@ and check fragments ---"
