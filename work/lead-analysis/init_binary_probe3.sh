#!/bin/bash
set -u
INIT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/elf/system/bin/init
echo "=== kickdog in init binary ==="
strings -a "$INIT" | grep -inE 'kickdog|InitWatchdog|OpenInitWatchdog|kick_dog' | head -20
echo "=== count ==="
strings -a "$INIT" | grep -ic 'kickdog'
echo "=== watchdog-ish strings ==="
strings -a "$INIT" | grep -i 'watchdog' | head -20
