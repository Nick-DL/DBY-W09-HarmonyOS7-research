#!/bin/bash
set -u
S=/var/tmp/w10sys/system
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/syscall-probe
echo "=== selinux label / xattr of donor render_service ==="
getfattr -d -m - "$S/bin/render_service" 2>&1 | head -5
getfattr -d -m security.selinux "$S/bin/render_service" 2>&1 | head -5
echo
echo "=== artifact hashes ==="
cd "$P"
sha256sum librtrace.so render_launcher render_probe.c analyze_render_syscalls.py 2>/dev/null
ls -la librtrace.so render_launcher 2>/dev/null
echo
echo "=== sample log head ==="
head -3 sample/render-syscall.qemu-sample.log 2>/dev/null
wc -l sample/render-syscall.qemu-sample.log 2>/dev/null
echo
echo "=== current dir listing ==="
ls -la
