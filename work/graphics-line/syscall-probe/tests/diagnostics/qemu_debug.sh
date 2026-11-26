#!/bin/bash
set -u
S=/var/tmp/w10sys/system
PROBE=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/syscall-probe
LIBPATH="$S/lib64:$S/lib:$S/lib64/ndk:$S/lib64/chipset-sdk-sp:$S/lib64/platformsdk:$S/lib64/chipset-sdk:$S/lib64/chipset-pub-sdk"

echo "=== test 1: bogus LD_PRELOAD -> does musl complain? ==="
timeout 5 qemu-aarch64 -L "$S" -E LD_LIBRARY_PATH="$LIBPATH" -E LD_PRELOAD=/nonexistent/nope.so \
  "$S/bin/render_service" 2>&1 | head -3
echo
echo "=== test 2: probe preload, grep loader/preload-related lines in stderr ==="
timeout 5 qemu-aarch64 -L "$S" -E LD_LIBRARY_PATH="$LIBPATH" -E LD_PRELOAD="$PROBE/librtrace.so" \
  "$S/bin/render_service" 2>&1 | grep -viE 'HiLogBase' | head -10
echo
echo "=== test 3: -strace, look for librtrace mmap/open of log / gettid etc ==="
rm -f /tmp/rt-strace.log /tmp/rt-qemu.log
timeout 6 qemu-aarch64 -strace -L "$S" -E LD_LIBRARY_PATH="$LIBPATH" -E LD_PRELOAD="$PROBE/librtrace.so" \
  -E RTRACE_LOG=/tmp/rt-qemu.log -E RTRACE_DEBUG=1 \
  "$S/bin/render_service" > /tmp/rt-strace.log 2>&1
echo "strace lines: $(wc -l < /tmp/rt-strace.log)"
grep -aE 'librtrace|rt-qemu|rt-strace' /tmp/rt-strace.log | head -10
echo "--- last 5 strace lines ---"
tail -5 /tmp/rt-strace.log
echo
echo "=== test 4: run a tiny musl dynamic binary with probe (param --help?) ==="
ls -la "$S/bin/param" 2>/dev/null
timeout 6 qemu-aarch64 -L "$S" -E LD_LIBRARY_PATH="$LIBPATH" -E LD_PRELOAD="$PROBE/librtrace.so" \
  -E RTRACE_LOG=/tmp/rt-param.log -E RTRACE_TARGET=param -E RTRACE_DEBUG=1 \
  "$S/bin/param" 2>&1 | head -5
echo "--- param probe log ---"
[ -f /tmp/rt-param.log ] && { wc -l /tmp/rt-param.log; head -10 /tmp/rt-param.log; } || echo "NO LOG"
echo
echo "=== files in /tmp ==="
ls -la /tmp/rt-*.log 2>/dev/null || echo "(none)"
