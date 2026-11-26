#!/bin/bash
set -u
S=/var/tmp/w10sys
echo "=== libs containing loadSelinuxPolicy / preLoadSelinuxPolicy ==="
grep -r -l 'loadSelinuxPolicy\|preLoadSelinuxPolicy' "$S/system/lib64/init" "$S/system/lib64" 2>/dev/null | head -10
echo
echo "=== strings in matching libs ==="
for f in $(grep -r -l 'loadSelinuxPolicy' "$S/system/lib64/init" 2>/dev/null | head -3); do
  echo "-- $f"
  strings -a "$f" | grep -a -iE 'selinux|policy' | head -15
done
