#!/bin/bash
# Build lab-upper seed v4: adds MANIFEST (deterministic file list) + patched libselinux + stubs.
set -eu
S=/var/tmp/w10sys/system/lib64
SRC=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/harness-v2/build/ds100/initramfs
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/h7lab/lab-upper
TAR=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/h7lab/lab-upper.tar
PATCHED=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/h7lab/patched-libselinux.z.so

rm -rf "$OUT"
mkdir -p "$OUT/system/lib64/platformsdk" "$OUT/system/lib64/init" "$OUT/system/lib64/chipset-sdk-sp"
count=0
for f in "$S"/platformsdk/*; do
  nm=$(basename "$f")
  tgt="$S/chipset-sdk-sp/$nm"
  if [ -f "$tgt" ]; then
    cp "$tgt" "$OUT/system/lib64/platformsdk/$nm"; chmod 0755 "$OUT/system/lib64/platformsdk/$nm"
    count=$((count+1))
  fi
done
cp "$S/chipset-sdk-sp/libselinux.z.so" "$PATCHED"
python3 - "$PATCHED" <<'PY'
import sys
p = sys.argv[1]
data = bytearray(open(p,'rb').read())
def patch(off, name):
    data[off:off+8] = bytes([0x00,0x00,0x80,0x52, 0xc0,0x03,0x5f,0xd6])
    print("patched", name, hex(off))
patch(0x1541c - 0x1000, "security_getenforce")
patch(0x14bc4 - 0x1000, "is_selinux_enabled")
open(p,'wb').write(data)
PY
cp "$PATCHED" "$OUT/system/lib64/platformsdk/libselinux.z.so"
cp "$PATCHED" "$OUT/system/lib64/chipset-sdk-sp/libselinux.z.so"
cp "$SRC/stub_bootdetector.so" "$OUT/system/lib64/init/libinit_bootDetector.z.so"
cp "$SRC/libload_policy_stub.so" "$OUT/system/lib64/libload_policy.z.so"
cp "$SRC/reboot_trap.so" "$OUT/system/lib64/reboot_trap.so"
cp "$SRC/kick_pid1.so" "$OUT/system/lib64/kick_pid1.so"
cp "$SRC/trace_lite.so" "$OUT/system/lib64/trace_lite.so"
chmod 0755 "$OUT"/system/lib64/*.so "$OUT"/system/lib64/init/*.so "$OUT"/system/lib64/chipset-sdk-sp/*.so

# MANIFEST: every file relative to the seed root
cd "$OUT"
find system -type f | sort > MANIFEST
echo "MANIFEST entries: $(wc -l < MANIFEST)"
du -sh "$OUT"
tar cf "$TAR" .
ls -l "$TAR"
