#!/bin/bash
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
CAND=$P/outputs/kernel-h7-port/kernel-candidate
echo "=== candidate dir ==="
ls -la "$CAND" "$CAND"/artifacts "$CAND"/reports "$CAND"/tools
echo
echo "=== probe file ==="
file "$CAND/tools/binder_feature_probe" 2>/dev/null || echo 'probe missing'
head -5 "$P/work/kernel-gap/kernel-candidate/logs/probe-build.log" 2>/dev/null
echo
echo "=== config diff (all 17) ==="
python3 - "$CAND/reports/config-diff-vs-device.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
print('device symbols:', d['device_symbols'], 'candidate:', d['candidate_symbols'], 'diffs:', d['diff_count'])
for x in d['diffs']:
    print(f"  {x['symbol']}: {x['device']} -> {x['candidate']}")
PY
echo
echo "=== work reports ==="
ls -la "$P/work/kernel-gap/kernel-candidate/reports"
echo
echo "=== candidate parse key lines ==="
grep -E '"(kernel_size|ramdisk_off|tail_off|tail_size|avb_footer_offsets|dtb_magic_offsets|sha256|candidate_size|VERIFIED)"' "$CAND/reports/boot-candidate-build.json" | head -20
echo
echo "=== manifest ==="
cat "$CAND/manifest.json"
echo
echo "=== SHA256SUMS ==="
cat "$CAND/SHA256SUMS"
