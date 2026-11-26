#!/bin/bash
# Extract config/params/timeout strings from libinit_bootDetector.z.so
set -u
A=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit
L=$A/elf/system/lib64/init/libinit_bootDetector.z.so
echo "=== bootfail related strings ==="
strings -a -n 4 "$L" | grep -iE 'bootfail|boot_fail|bootevent|boot\.completed|timer|timeout|retry|ctrl|suspend|resume|abort|stage' | head -120
echo
echo "=== filesystem paths ==="
strings -a -n 4 "$L" | grep -E '^/(system|vendor|data|dev|proc|sys|log)' | head -40
echo
echo "=== numeric-looking strings ==="
strings -a -n 3 "$L" | grep -E '^[0-9]+$' | head -40
echo
echo "=== cfg files with timeout/bootfail service entries ==="
grep -r -n -E 'timeout|bootfail|bootevent' "$A/evidence/config-trees/system-etc-init/" 2>/dev/null | head -40
