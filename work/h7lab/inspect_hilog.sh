#!/bin/bash
S=/var/tmp/w10sys
echo "=== hilog libs found ==="
find "$S" -name 'libhilog*' 2>/dev/null | head -10
echo
for f in $(find "$S" -name 'libhilog*' 2>/dev/null | head -6); do
  echo "---- $f"
  strings -a "$f" 2>/dev/null | grep -a -E 'hilogd|/dev/socket|/dev/unix|dgram|socket' | head -20
done
echo
echo "=== hilogd binary socket paths ==="
HD=$(find "$S" -name 'hilogd' -type f 2>/dev/null | head -1)
echo "hilogd=$HD"
if [ -n "$HD" ]; then strings -a "$HD" | grep -a -E 'hilogd|/dev/socket|/dev/unix' | head -20; fi
