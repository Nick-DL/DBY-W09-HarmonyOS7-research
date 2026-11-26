#!/bin/bash
# tests/validate_all.sh — one-shot offline validation of the render syscall probe.
#  1) build librtrace.so + verify musl-loadable ELF properties
#  2) analyzer self-test (synthetic log)
#  3) qemu functional test: musl-crt payload exercising open/ioctl/mmap/mprotect/access/stat
#  4) qemu smoke: real H7 render_service + probe, then run the analyzer on the log
set -u
cd "$(dirname "$0")/.."   # syscall-probe/
PROBE=$PWD
S=/var/tmp/w10sys/system
LIBPATH="$S/lib64:$S/lib:$S/lib64/ndk:$S/lib64/chipset-sdk-sp:$S/lib64/platformsdk:$S/lib64/chipset-sdk:$S/lib64/chipset-pub-sdk"
RC=0

echo "########## 1) build ##########"
bash build_probe.sh > /tmp/v_build.log 2>&1 && grep -E 'built:|no DT_NEEDED|no undefined' /tmp/v_build.log || { cat /tmp/v_build.log; RC=1; }

echo
echo "########## 2) verify ELF ##########"
bash verify_so.sh > /tmp/v_verify.log 2>&1 && tail -1 /tmp/v_verify.log || { tail -20 /tmp/v_verify.log; RC=1; }
grep -E 'NEEDED|undefined dynamic|R_AARCH64|VERDICT' /tmp/v_verify.log | sed 's/^/  /'

echo
echo "########## 3) analyzer self-test ##########"
python3 analyze_render_syscalls.py --self-test || RC=1

echo
echo "########## 4) qemu payload selftest ##########"
bash tests/run_qemu_selftest.sh > /tmp/v_payload.log 2>&1 && grep -E 'SELFTEST|log lines|F=ioctl' /tmp/v_payload.log | head -12 || { tail -30 /tmp/v_payload.log; RC=1; }

echo
echo "########## 5) qemu render_service smoke ##########"
rm -f /tmp/render-syscall.log
timeout 15 qemu-aarch64 -L "$S" -E LD_LIBRARY_PATH="$LIBPATH" -E LD_PRELOAD="$PROBE/librtrace.so" \
    -E RTRACE_DEBUG=0 "$S/bin/render_service" > /tmp/v_render.out 2>&1
echo "qemu render exit: $? (124=timeout expected)"
if [ -f /tmp/render-syscall.log ]; then
    echo "probe log lines: $(wc -l < /tmp/render-syscall.log)"
    mkdir -p sample
    tail -300 /tmp/render-syscall.log > sample/render-syscall.qemu-sample.log
    echo "sample saved: sample/render-syscall.qemu-sample.log ($(wc -l < sample/render-syscall.qemu-sample.log) lines)"
    python3 analyze_render_syscalls.py /tmp/render-syscall.log --comm qemu-aarch64 \
        --last 15 --window-ms 1000 --out /tmp/v_render_report.md > /tmp/v_analyze.log 2>&1 && \
        { echo "analyzer ok"; grep -E '记录数|最后一次 open|最后一次 ioctl' /tmp/v_render_report.md | head -6; } || { tail -20 /tmp/v_analyze.log; RC=1; }
else
    echo "FAIL: no probe log"; RC=1
fi

echo
[ "$RC" = 0 ] && echo "VALIDATE_ALL: PASS" || echo "VALIDATE_ALL: FAIL($RC)"
exit "$RC"
