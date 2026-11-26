#!/bin/bash
set -u
S=/var/tmp/w10sys/system
PROBE=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/syscall-probe
echo "=== musl loader location ==="
find "$S" -maxdepth 3 -name 'ld-musl-aarch64.so.1' 2>/dev/null | head
echo "=== NEEDED libs present? ==="
for lib in librender_service.z.so librender_service_base.z.so libutils.z.so libhilog.so libipc_single.z.so libc.so libc++.so; do
  p=$(find "$S" -maxdepth 3 -name "$lib" 2>/dev/null | head -1)
  echo "$lib -> ${p:-MISSING}"
done
echo
echo "=== qemu version ==="
qemu-aarch64 --version | head -1
echo
echo "=== run render_service under qemu with probe (10s timeout) ==="
rm -f /tmp/rt-qemu.log
timeout 12 qemu-aarch64 -L "$S" \
  -E LD_LIBRARY_PATH="$S/lib64:$S/lib:$S/lib64/ndk:$S/lib64/chipset-sdk-sp:$S/lib64/platformsdk:$S/lib64/chipset-sdk:$S/lib64/chipset-pub-sdk" \
  -E LD_PRELOAD="$PROBE/librtrace.so" \
  -E RTRACE_LOG=/tmp/rt-qemu.log \
  -E RTRACE_TARGET=render_service \
  -E RTRACE_FSYNC_MS=0 \
  -E RTRACE_DEBUG=1 \
  "$S/bin/render_service" > /tmp/rt-qemu.out 2>&1
echo "qemu exit: $?"
echo "--- stdout/stderr (first 30) ---"
head -30 /tmp/rt-qemu.out
echo
echo "=== probe log ==="
if [ -f /tmp/rt-qemu.log ]; then wc -l /tmp/rt-qemu.log; head -40 /tmp/rt-qemu.log; else echo "NO LOG FILE (probe ctor not run or failed to write)"; fi
