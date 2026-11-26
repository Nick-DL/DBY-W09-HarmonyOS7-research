#!/bin/bash
# Survey part 2: donor filesystem availability, latest outputs, kernel reference files.
set -u
ROOT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
echo '=== WSL mounts of donor images ==='
mount | grep -E '/var/tmp/(w10|h7|matepad)' || echo '(none mounted by name)'
echo
echo '=== /var/tmp top-level dirs (recent) ==='
ls -lat /var/tmp | head -25
echo
echo '=== /var/tmp/w10sys ==='
ls -la /var/tmp/w10sys 2>/dev/null | head -15
echo '=== /var/tmp/w10sys/system ==='
ls -la /var/tmp/w10sys/system 2>/dev/null | head -20
echo '=== /var/tmp/w10mnt-vendor ==='
ls -la /var/tmp/w10mnt-vendor 2>/dev/null | head -15
echo
echo '=== latest outputs dirs ==='
ls -lat "$ROOT/outputs" | head -25
echo
echo '=== recent kallsyms/config evidence files ==='
find "$ROOT/work" "$ROOT/outputs" -maxdepth 3 -type f \( -name '*kallsyms*' -o -name '*proc*dev*' -o -name '*filesystems*' -o -name '*config*' \) -newermt '2026-11-08 00:00' 2>/dev/null | head -30
echo
echo '=== lead-analysis notes candidates (md/txt newest) ==='
find "$ROOT/work/lead-analysis" -maxdepth 1 -type f \( -name '*.md' -o -name '*.txt' -o -name '*.json' \) -printf '%TY-%Tm-%Td %TH:%TM %s %p\n' 2>/dev/null | sort -r | head -20
echo
echo '=== kernel-src files headers (origin) ==='
for f in "$ROOT"/work/lead-analysis/kernel-src/*.c; do
  echo "--- $(basename "$f")"; head -12 "$f" | grep -E 'SPDX|Copyright|#include' | head -3
done 2>/dev/null | head -40
