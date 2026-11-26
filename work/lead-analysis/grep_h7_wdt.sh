#!/bin/bash
set -u
A=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit
echo "=== H7 binaries referencing hw_shutdown_watchdog ==="
grep -r -a -l 'hw_shutdown_watchdog' "$A/elf" 2>/dev/null | head -10
echo "=== H7 binaries referencing power_watchdog ==="
grep -r -a -l 'power_watchdog' "$A/elf" 2>/dev/null | head -10
echo "=== H7 binaries referencing watchdog (any) ==="
grep -r -a -l 'watchdog' "$A/elf" 2>/dev/null | head -20
echo "=== donor /system/lib64/init listing (audit) ==="
ls "$A/elf/system/lib64/init" 2>/dev/null | head -20
echo "=== lcdscreen.cfg content ==="
head -100 "$A/evidence/config-trees/vendor-etc-init/lcdscreen.cfg" 2>/dev/null
