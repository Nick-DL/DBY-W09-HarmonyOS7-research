#!/system/bin/sh
echo "=== rdtrace_bytes status ==="
grep -a 'rdtrace' /cache/h7-bringup/preinit-status.txt 2>/dev/null
echo "=== R87 marker ==="
grep -a 'R87' /cache/h7-bringup/h7-kmsg-ds.txt 2>/dev/null | head -3
echo "=== overlay upper contents (system/lib64) ==="
ls -l /mnt/ovl 2>/dev/null
echo "=== render-syscall ==="
ls -l /cache/h7-bringup/render-syscall.log 2>/dev/null || echo MISSING
echo "=== last kmsg 12 ==="
tail -c 1500 /cache/h7-bringup/h7-kmsg-ds.txt 2>/dev/null | strings | tail -12
