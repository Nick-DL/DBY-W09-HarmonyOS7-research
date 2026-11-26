#!/bin/bash
set -eu
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
CAND=$P/outputs/kernel-h7-port/kernel-candidate
WORK=$P/work/kernel-gap/kernel-candidate
cp -f "$P/outputs/kernel-h7-port/FLASH-PLAN.md" "$WORK/FLASH-PLAN.md"
rm -f "$WORK/reports/candidate-recovery-parse.txt" "$WORK/reports/candidate-recovery-parse.json" \
      "$WORK/reports/recovery-candidate-build.json"
echo '=== final artifacts ==='
ls -la "$CAND"
echo
echo '=== work tree ==='
find "$WORK" -maxdepth 2 -type f | sed "s#$P/##" | sort
echo
echo '=== probe ELF ==='
readelf -h "$CAND/tools/binder_feature_probe" | grep -E 'Class|Machine|Type|Entry'
readelf -d "$CAND/tools/binder_feature_probe" 2>/dev/null | head -3 || true
echo
echo '=== key hashes ==='
sha256sum "$CAND/recovery-patched-kernel.img" "$CAND/boot-candidate.img" \
          "$CAND/stock/recovery-factory.img" "$CAND/artifacts/Image.gz"
echo
echo '=== FLASH-PLAN size/lines ==='
wc -l -c "$P/outputs/kernel-h7-port/FLASH-PLAN.md"
