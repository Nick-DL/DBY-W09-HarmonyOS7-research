#!/bin/bash
# Read-only: map DBY variants to board-ids, locate live.dts, check merge tooling, cross-compare 4.3 firmware.
set -u
K=${K:-/var/tmp/matepad11-kernel4-reference}
Q=$K/arch/arm64/boot/dts/vendor/qcom/kona
echo "=== /var/tmp/dtree ==="
ls -la /var/tmp/dtree 2>/dev/null
echo "=== live.dts first line / size ==="
wc -l /var/tmp/dtree/live.dts 2>/dev/null || echo "missing live.dts"
echo "=== copy live.dts to project outputs ==="
mkdir -p /mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/dt-analysis
cp -f /var/tmp/dtree/live.dts /mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/dt-analysis/live.dts 2>/dev/null && echo copied
echo "=== merge tooling ==="
for t in fdtoverlay dtc fdtget fdtput; do command -v $t >/dev/null && echo "$t: $(command -v $t)"; done
ls "$K/scripts/dtc/" | head -20
echo "=== DBY variant board-id / board_name / hw_version ==="
for d in "$Q"/DBY/W09_V*; do
  echo "--- $(basename "$d") ---"
  grep -nE 'qcom,board-id|qcom,boardid|qcom,board_name|product_name|hardware_version|model =' "$d/overlay.dts" | sed 's/^/   /'
done
echo "=== DBR/GOT/MRR board-ids (context) ==="
for d in "$Q"/DBR/W09_VB "$Q"/GOT/* "$Q"/MRR/*; do
  [ -f "$d/overlay.dts" ] || continue
  echo "--- ${d#$Q/} ---"
  grep -nE 'qcom,board-id|qcom,boardid|qcom,board_name' "$d/overlay.dts" | head -5 | sed 's/^/   /'
done
echo "=== image hashes (baseline vs 4.3 package) ==="
B=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/baseline-20261107
F=/mnt/d/MatePad11/DBY_W09_HarmonyOS_4.3_GMS_By_WQSQW/images
sha256sum "$B/boot.img" "$B/dtbo.img" "$F/boot.img" "$F/dtbo.img" 2>/dev/null
echo "=== 4.3 firmware dir extra ==="
ls "$F" 2>/dev/null | head -5
ls "$F" 2>/dev/null | wc -l
