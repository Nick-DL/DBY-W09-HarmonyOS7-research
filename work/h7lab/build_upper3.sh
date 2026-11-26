#!/bin/bash
# Build lab-upper seed v3: platformsdk real files + bootfail stubs + PATCHED libselinux.z.so
# (security_getenforce / is_selinux_enabled forced to "permissive/disabled" so H7 init
#  gets past its load_policy step inside the Android kernel).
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

# --- patch H7 libselinux.z.so: make SELinux look disabled/permissive ---
ORIG="$S/chipset-sdk-sp/libselinux.z.so"
cp "$ORIG" "$PATCHED"
python3 - "$PATCHED" <<'PY'
import sys, struct
p = sys.argv[1]
data = bytearray(open(p,'rb').read())
# section .text vaddr 0xea4c, file off 0xda4c => file_off = vaddr - 0x1000
def patch(off, name):
    # mov w0, #0 ; ret
    data[off:off+8] = bytes([0x00,0x00,0x80,0x52, 0xc0,0x03,0x5f,0xd6])
    print("patched", name, "at file off", hex(off))
patch(0x1541c - 0x1000, "security_getenforce")
patch(0x14bc4 - 0x1000, "is_selinux_enabled")
open(p,'wb').write(data)
PY
cp "$PATCHED" "$OUT/system/lib64/platformsdk/libselinux.z.so"
cp "$PATCHED" "$OUT/system/lib64/chipset-sdk-sp/libselinux.z.so"

# bootfail / policy stubs
cp "$SRC/stub_bootdetector.so" "$OUT/system/lib64/init/libinit_bootDetector.z.so"
cp "$SRC/libload_policy_stub.so" "$OUT/system/lib64/libload_policy.z.so"
cp "$SRC/reboot_trap.so" "$OUT/system/lib64/reboot_trap.so"
cp "$SRC/kick_pid1.so" "$OUT/system/lib64/kick_pid1.so"
cp "$SRC/trace_lite.so" "$OUT/system/lib64/trace_lite.so"
chmod 0755 "$OUT"/system/lib64/*.so "$OUT"/system/lib64/init/*.so "$OUT"/system/lib64/chipset-sdk-sp/*.so

echo "platformsdk copied=$count (libselinux patched)"
du -sh "$OUT"
cd "$OUT"
tar cf "$TAR" .
ls -l "$TAR"
