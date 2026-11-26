#!/bin/bash
# task-15: assemble the candidate kernel bundle + candidate boot.img/recovery.img.
# Read-only towards device; no flashing/reboot. All outputs under
#   outputs/kernel-h7-port/kernel-candidate/   (deliverables)
#   work/kernel-gap/kernel-candidate/reports/  (copies of build/parse reports)
set -eu
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
BUILD=/var/tmp/matepad11-kernel4-kgapbuild
CAND=$P/outputs/kernel-h7-port/kernel-candidate
WORK=$P/work/kernel-gap/kernel-candidate
STOCK_BOOT=$P/outputs/baseline-20261107/boot.img
STOCK_RECOVERY=$P/outputs/flash-readiness/backup/recovery.live.img
mkdir -p "$CAND"/{artifacts,patches,scripts,tools,reports} "$WORK/reports" "$WORK/logs"

echo "=== 1) candidate kernel artifacts ==="
cp -f "$BUILD/arch/arm64/boot/Image.gz" "$CAND/artifacts/Image.gz"
cp -f "$BUILD/System.map" "$CAND/artifacts/System.map"
cp -f "$BUILD/.config" "$CAND/artifacts/kernel.config"
cp -f "$BUILD/include/generated/utsrelease.h" "$CAND/artifacts/utsrelease.h"
gzip -t "$CAND/artifacts/Image.gz" && echo "Image.gz gzip OK"
gunzip -c "$CAND/artifacts/Image.gz" > /tmp/candidate-Image
python3 - <<'PY'
from pathlib import Path
import struct
img = Path('/tmp/candidate-Image').read_bytes()
magic = img[0x38:0x3c]
print('decompressed Image size:', len(img))
print('arm64 image magic @0x38:', magic, '(expect b"ARM\\x64")')
print('image_size field:', struct.unpack_from('<Q', img, 0x10)[0])
print('text_offset:', hex(struct.unpack_from('<Q', img, 0x08)[0]))
PY
cp -f /tmp/candidate-Image "$CAND/artifacts/Image" 2>/dev/null || true

echo "=== 2) patches + build scripts ==="
cp -f "$P"/outputs/kernel-h7-port/patches/*.patch "$CAND/patches/" 2>/dev/null || true
cp -f "$P/work/lead-analysis/kernel-gap/scripts/16_build_candidate_kernel.sh" "$CAND/scripts/"
cp -f "$WORK/scripts/parse_boot_image.py" "$WORK/scripts/build_boot_candidate.py" \
      "$WORK/scripts/config_diff.py" "$CAND/scripts/"
cp -f "$P/work/lead-analysis/kernel-gap/minimal-set.md" "$CAND/reports/h7-kernel-minimal-set.md" 2>/dev/null || true

echo "=== 3) config diff vs device /proc/config.gz snapshot ==="
python3 "$CAND/scripts/config_diff.py" \
  "$P/outputs/baseline-20261107/kernel.config" "$CAND/artifacts/kernel.config" \
  "$CAND/reports/config-diff-vs-device.json"

echo "=== 4) UTS + vermagic check ==="
cat "$CAND/artifacts/utsrelease.h"
strings -a "$CAND/artifacts/Image" 2>/dev/null | grep -m3 -E '^4\.19\.157' || true

echo "=== 5) probe tool (static aarch64, no libc) ==="
clang --target=aarch64-linux-gnu -nostdlib -static -ffreestanding -fno-builtin \
  -fno-stack-protector -fno-pic -O1 -fuse-ld=lld -Wl,-e,_start \
  -o "$CAND/tools/binder_feature_probe" "$WORK/tools/binder_feature_probe.c" 2> "$WORK/logs/probe-build.log" || {
    echo "probe build failed (see $WORK/logs/probe-build.log) - continuing"; }
cp -f "$WORK/tools/binder_feature_probe.c" "$WORK/tools/binder_feature_probe.py" "$CAND/tools/" 2>/dev/null || true
[ -f "$CAND/tools/binder_feature_probe" ] && file "$CAND/tools/binder_feature_probe" && ls -la "$CAND/tools/binder_feature_probe"

echo "=== 6) parse stock images (read-only) ==="
python3 "$CAND/scripts/parse_boot_image.py" "$STOCK_BOOT" > "$WORK/reports/stock-boot-parse.txt"
python3 "$CAND/scripts/parse_boot_image.py" "$STOCK_RECOVERY" > "$WORK/reports/stock-recovery-parse.txt"
cp -f /tmp/boot-parse-last.json "$WORK/reports/stock-recovery-parse.json" || true

echo "=== 7) build candidate boot.img (fixed layout) ==="
python3 "$WORK/scripts/build_boot_candidate.py" \
  --stock "$STOCK_BOOT" --kernel "$CAND/artifacts/Image.gz" \
  --out "$CAND/boot-candidate.img" \
  --report "$CAND/reports/boot-candidate-build.json" | tail -25
cp -f "$CAND/reports/boot-candidate-build.json" "$WORK/reports/"

echo "=== 8) build candidate recovery.img (fixed layout, stage-0 channel) ==="
python3 "$WORK/scripts/build_boot_candidate.py" \
  --stock "$STOCK_RECOVERY" --kernel "$CAND/artifacts/Image.gz" \
  --out "$CAND/recovery-candidate.img" \
  --report "$CAND/reports/recovery-candidate-build.json" | tail -25
cp -f "$CAND/reports/recovery-candidate-build.json" "$WORK/reports/"

echo "=== 9) re-parse candidates ==="
python3 "$CAND/scripts/parse_boot_image.py" "$CAND/boot-candidate.img" > "$WORK/reports/candidate-boot-parse.txt"
python3 "$CAND/scripts/parse_boot_image.py" "$CAND/recovery-candidate.img" > "$WORK/reports/candidate-recovery-parse.txt"
cp -f /tmp/boot-parse-last.json "$WORK/reports/candidate-recovery-parse.json" || true

echo "=== 10) hashes/manifest ==="
python3 - <<PY
import hashlib, json
from pathlib import Path
cand = Path('$CAND')
rows = {}
for f in sorted(cand.rglob('*')):
    if f.is_file() and f.name not in ('SHA256SUMS', 'manifest.json'):
        rows[str(f.relative_to(cand))] = {'size': f.stat().st_size,
                                          'sha256': hashlib.sha256(f.read_bytes()).hexdigest()}
(cand / 'SHA256SUMS').write_text(''.join(f"{v['sha256']}  {k}\n" for k, v in rows.items()))
boot = rows.get('boot-candidate.img', {})
rec = rows.get('recovery-candidate.img', {})
img = rows.get('artifacts/Image.gz', {})
manifest = {
  'task': 'task-15 candidate kernel boot.img integration',
  'note': 'offline build only; no device flash/reboot performed',
  'kernel_image': img,
  'boot_candidate': boot,
  'recovery_candidate': rec,
  'stock_boot': {'path': 'outputs/baseline-20261107/boot.img',
                 'size': 100663296,
                 'sha256': '678e06c999c95590cd1aaca4ff0760e75a08d671b40afe9dce23e482ad9e6163'},
  'stock_recovery_live': {'path': 'outputs/flash-readiness/backup/recovery.live.img',
                          'size': 100663296,
                          'sha256': '956417584d2deb409761316f262732859e356a15cb5fe85436df3d5f141c5548'},
}
(cand / 'manifest.json').write_text(json.dumps(manifest, indent=1))
print(json.dumps(manifest, indent=1))
PY
echo "=== bundle done ==="
ls -la "$CAND"
