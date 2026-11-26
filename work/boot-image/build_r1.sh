#!/bin/bash
# Build R1: custom recovery_ramdisk for zero-risk recovery-mode bringup, plus
# the K1 candidate: stock recovery.img with our rebuilt kernel (not flashed yet).
# Run in WSL: wsl -d Ubuntu -u root -- bash /mnt/d/.../build_r1.sh
set -eu
ROOT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
BI="$ROOT/work/boot-image"
OUT="$ROOT/outputs/candidate-r1"
KERNEL_ARCHIVE="$ROOT/outputs/kernel-compilecheck-20261107"
mkdir -p "$OUT/initrd-root" "$OUT/initrd-root/dev" "$OUT/initrd-root/proc" "$OUT/initrd-root/sys" \
         "$OUT/initrd-root/mnt" "$OUT/initrd-root/tmp"

CFLAGS="-target aarch64-linux-gnu -nostdlib -static -O2 -fno-stack-protector -fno-builtin -fuse-ld=lld -Wl,-e,_start"

echo "== build recovery shim + preinit_diag =="
clang $CFLAGS -o "$BI/recovery/shim" "$BI/recovery/shim.c"
clang $CFLAGS -o "$BI/recovery/preinit_diag" "$BI/recovery/preinit_diag.c"
cp "$BI/recovery/shim" "$OUT/initrd-root/init"
chmod 755 "$OUT/initrd-root/init" "$BI/recovery/preinit_diag"

echo "== build recovery_ramdisk image (36 MiB partition) =="
python3 "$BI/make_initrd_image.py" \
  --root "$OUT/initrd-root" \
  --header-from /mnt/d/MatePad11/DBY_W09_HarmonyOS_4.3_GMS_By_WQSQW/images/recovery_ramdisk.img \
  --partition-size 37748736 \
  --out "$OUT/recovery_ramdisk-bringup-r1.img" \
  --report "$OUT/recovery_ramdisk-bringup-r1.json" | tee "$OUT/r1-build-report.txt"

echo "== validate recovery_ramdisk image =="
python3 - "$OUT/recovery_ramdisk-bringup-r1.img" <<'PY'
import sys, struct, gzip, hashlib, pathlib
p = pathlib.Path(sys.argv[1]); b = p.read_bytes()
assert len(b) == 37748736, len(b)
assert b[:8] == b'ANDROID!'
ksize,kaddr,rsize,raddr,ssize,saddr,taddr,page,ver,osver = struct.unpack_from('<10I', b, 8)
print(f'header: kernel_size={ksize} ramdisk_size={rsize} page={page} hdrver={ver}')
assert ksize == 0 and page == 2048 and ver == 0
data = gzip.decompress(b[page:page+rsize])
assert data[:6] == b'070701'
names = []
pos = 0
while True:
    f = [int(data[pos+6+i*8:pos+14+i*8],16) for i in range(13)]
    nm = data[pos+110:pos+110+f[11]-1].decode(); doff=(pos+110+f[11]+3)//4*4
    pos = (doff+f[6]+3)//4*4
    if nm == 'TRAILER!!!': break
    names.append((nm,f[1],f[6]))
for n,m,s in names: print(f'  {oct(m)} {s:>8} {n}')
init = [x for x in names if x[0].lstrip('/')=='init']
assert init, 'missing /init'
print('cpio entries:', len(names))
print('img sha256:', hashlib.sha256(b).hexdigest())
print('VALIDATION PASSED')
PY

echo "== build K1 recovery.img (stock recovery + our kernel, not for flashing yet) =="
if [ -f "$KERNEL_ARCHIVE/Image.gz" ]; then
python3 "$BI/build_kernel_bootimg.py" \
  --stock /mnt/d/MatePad11/DBY_W09_HarmonyOS_4.3_GMS_By_WQSQW/images/recovery.img \
  --kernel "$KERNEL_ARCHIVE/Image.gz" \
  --out "$OUT/recovery-k1-custom-kernel.img" \
  --report "$OUT/recovery-k1-custom-kernel.json" | tee "$OUT/k1-build-report.txt"
else
  echo "Image.gz not found, skip K1"
fi

echo "== final artifacts =="
ls -l "$OUT"
sha256sum "$OUT"/*.img 2>/dev/null | tee "$OUT/sha256sums.txt" || true
