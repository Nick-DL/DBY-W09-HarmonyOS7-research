#!/bin/bash
# Inspect libinit_bootDetector plugin: config file, params, timer control.
set -u
A=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit
L=$A/elf/system/lib64/init/libinit_bootDetector.z.so
ls -l "$L"
echo "=== strings (filtered) ==="
strings -a "$L" | grep -vE '^_Z|^__cxx|^GCC|^\.rodata' | head -200
echo
echo "=== configs mentioning bootDetector/plugins/bootevent ==="
grep -r -l -E 'bootDetector|bootevent|plugin' "$A/evidence/config-trees/system-etc-init/" 2>/dev/null | head -10
echo "--- init.cfg plugin section ---"
grep -n -A15 -E '"plugins"|plugin' "$A/evidence/config-trees/system-etc-init.cfg" 2>/dev/null | head -60
