#!/system/bin/sh
K=/cache/h7-bringup/h7-kmsg-ds.txt
echo "=== R87 marker lines ==="
grep -a 'R87' "$K" 2>/dev/null | head -5
echo "=== render/rtrace lines ==="
grep -a -E 'render|RTRACE|Rtrace|rdtrace' "$K" 2>/dev/null | tail -12
echo "=== render-syscall.log ==="
ls -l /cache/h7-bringup/render-syscall.log 2>/dev/null || echo MISSING
echo "=== preinit-status mask/rd lines ==="
grep -a -E 'rdtrace|mask' /cache/h7-bringup/preinit-status.txt 2>/dev/null | tail -6
echo "=== kmsg tail ==="
tail -c 3000 "$K" 2>/dev/null | strings | tail -25
