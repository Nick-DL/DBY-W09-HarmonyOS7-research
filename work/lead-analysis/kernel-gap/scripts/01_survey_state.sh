#!/bin/bash
# Survey the current workspace state for the kernel interface gap audit.
set -u
ROOT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
echo '=== work/lead-analysis subdirs ==='
for d in "$ROOT"/work/lead-analysis/*/; do echo "--- $d"; ls "$d" | head -20; done 2>/dev/null
echo
echo '=== newest 40 files in work/lead-analysis (top-level) ==='
ls -lat "$ROOT/work/lead-analysis" | head -45
echo
echo '=== work/dby4-kernel-reference git ==='
cd "$ROOT/work/dby4-kernel-reference" || exit 1
git log --oneline -3 2>/dev/null
git status --short 2>/dev/null | head -5
echo "checked-out files: $(git ls-files | wc -l)"
echo '--- .config / defconfig ---'
git ls-files | grep -E '(^\.config|defconfig|configs/.*config)$' | head -20
echo
echo '=== WSL /var/tmp mounts / dirs of interest ==='
ls -d /var/tmp/w10* /var/tmp/matepad11* /var/tmp/h7* 2>/dev/null
mount | grep -E 'w10|h7|10sys|w10mnt' | head -20
echo
echo '=== /var/tmp/w10sys top ==='
ls /var/tmp/w10sys 2>/dev/null | head -20
echo '=== /var/tmp/w10mnt-vendor top ==='
ls /var/tmp/w10mnt-vendor 2>/dev/null | head -20
echo
echo '=== outputs newest dirs ==='
ls -lat "$ROOT/outputs" | head -20
