#!/bin/bash
set -u
A=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/evidence/config-trees
echo "=== all wait/mount cmds in system-etc-init ==="
grep -r -h -oE '"(wait|mount|mount_fstab_sp|write|start|symlink|chown|copy|load_[a-z_]+)[^"]*"' "$A/system-etc-init" 2>/dev/null | sort -u | head -80
echo
echo "=== vendor-etc-init: wait/mount for block devices ==="
grep -r -h -oE '"(wait|mount|mkdir|symlink|chown|write)[^"]*"' "$A/vendor-etc-init" 2>/dev/null | sort -u | grep -E '/dev|by-name|/proc|/sys' | head -60
echo
echo "=== devices referenced anywhere in configs ==="
grep -r -h -oE '/dev/[A-Za-z0-9_/.-]+' "$A" 2>/dev/null | sort | uniq -c | sort -rn | head -40
