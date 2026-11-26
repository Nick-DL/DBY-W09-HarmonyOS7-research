#!/bin/bash
set -u
INIT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/elf/system/bin/init
echo "=== kickdog/watchdog strings ==="
strings -a "$INIT" | grep -iE 'kickdog|InitWatchdog|watchdog|kick_dog|kick dog' | head -40
echo
echo "=== init watchdog file paths? ==="
strings -a "$INIT" | grep -E 'init_watchdog|watchdog' | head -20
