#!/bin/bash
# One-line build status for polling.
W=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/kernel-h7-port
L=$W/logs/kernel-h7-build.log
OUT=/var/tmp/matepad11-kernel4-h7build
echo "log_lines=$(wc -l < "$L" 2>/dev/null || echo 0) obj_events=$(grep -cE '^  (CC|LD|AR|GEN|AS|HOSTCC)' "$L" 2>/dev/null || echo 0)"
echo "log_tail:"; tail -3 "$L" 2>/dev/null
echo "image:"; ls -la "$OUT/arch/arm64/boot/Image.gz" 2>/dev/null || echo 'not yet'
echo "exit:"; cat "$W/logs/build-exit.txt" 2>/dev/null || echo 'still running'
echo "wsl_procs=$(pgrep -c -f 'make.*Image.gz' 2>/dev/null || echo 0)"
