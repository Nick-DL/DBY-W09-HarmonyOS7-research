#!/bin/bash
# Inspect H7 hilog client/server library strings and config for socket path/protocol.
set -u
A=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit
L=$A/elf/system/lib64/libhilog_inner.so
echo "=== libhilog_inner.so strings (socket/hilog/param) ==="
strings -a "$L" | grep -E 'unix|socket|hilog|/dev|Hilog|version|Version|header|Header|SOCK|send|recv' | head -80
echo
echo "=== all /dev paths in libhilog_inner ==="
strings -a "$L" | grep -E '^/dev|^/tmp|^/data|^/system|^/vendor|^/proc|^/sys' | sort -u | head -40
echo
echo "=== hilogd.cfg ==="
cat "$A/evidence/config-trees/system-etc-init/hilogd.cfg" 2>/dev/null || true
echo
echo "=== hilog.para ==="
cat "$A/evidence/config-trees/system-etc-param/hilog.para" 2>/dev/null || true
echo
echo "=== libhilog.so strings (client API) ==="
strings -a "$A/elf/system/lib64/platformsdk/libhilog.so" | grep -E 'unix|socket|/dev|hilog_input|control' | head -30
