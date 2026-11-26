#!/bin/bash
set -u
F=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/elf/system/lib64/init/autorun/libkickdog.z.so
echo "=== libkickdog: strings (filtered) ==="
strings -a -n 3 "$F" | grep -vE '^_Z|^__|register_frame|GNU|^\.|^libkickdog|^kickdog' | head -140
echo
echo "=== libkickdog: full strings with offsets matching watch/kick/proc/sys/dev ==="
strings -a -t x -n 3 "$F" | grep -iE 'watch|kick|proc|sys/|/dev|timer|signal|hook|bootstage' | head -80
echo
echo "=== libkickdog dynsym FUNC ==="
readelf -sW "$F" 2>/dev/null | awk '$4=="FUNC"' | head -40
echo
echo "=== kernel source: kickdog / user watchdog / kick,init ==="
K=/var/tmp/matepad11-kernel4-reference
grep -rn 'kick,init\|kickdog\|Kickdog\|kick_dog\|user_stack' "$K" --include='*.c' --include='*.h' --include='Kconfig*' 2>/dev/null | head -30
echo
echo "=== kernel config: watchdog/kick ==="
grep -inE 'WATCHDOG|KICK|REBOOT_WDT|SOFTLOCKUP' /mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/baseline-20261107/kernel.config | head -40
