#!/bin/bash
# Build K0: complete RAM-boot image = custom kernel + C5 H7 initrd + stock DT block.
set -eu
ROOT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
OUT="$ROOT/outputs/candidate-ramboot-k0"
mkdir -p "$OUT"
STOCKBOOT=/mnt/d/MatePad11/DBY_W09_HarmonyOS_4.3_GMS_By_WQSQW/images/boot.img
KERNEL="$ROOT/outputs/kernel-h7-port/Image.gz"
C5IMG="$ROOT/outputs/candidate-h7-c5/recovery_ramdisk-h7-c5.img"
echo "== extract C5 initrd gz =="
python3 - "$C5IMG" /var/tmp/c5-initrd.gz <<'PY'
import sys, pathlib, struct
b = pathlib.Path(sys.argv[1]).read_bytes()
assert b[:8] == b'ANDROID!'
f = list(struct.unpack_from('<10I', b, 8))
page, rsize = f[7], f[2]
gz = b[page:page+rsize]
pathlib.Path(sys.argv[2]).write_bytes(gz)
print(f'page={page} rsize={rsize} gz_head={gz[:2].hex()}')
PY
echo "== build ramboot image =="
python3 "$ROOT/work/boot-image/build_ramboot.py" \
  --stock-boot "$STOCKBOOT" \
  --kernel "$KERNEL" \
  --initrd /var/tmp/c5-initrd.gz \
  --out "$OUT/ramboot-k0.img" \
  --report "$OUT/report.json" | tail -25
sha256sum "$OUT/ramboot-k0.img" | tee "$OUT/sha256sums.txt"
ls -l "$OUT"
echo "== check compiled kernel config for devtmpfs/binder =="
grep -E 'CONFIG_DEVTMPFS|CONFIG_ANDROID_BINDERFS|CONFIG_ANDROID_BINDER_DEVICES|CONFIG_MODULE_SIG_FORCE' "$ROOT/outputs/kernel-h7-port/kernel.config" || true
