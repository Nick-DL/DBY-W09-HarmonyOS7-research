#!/bin/bash
set -u
S=/var/tmp/w10sys
echo "=== sandbox dir ==="
ls -l "$S/system/etc/sandbox" 2>/dev/null
echo
echo "=== chipset-sandbox.json ==="
cat "$S/system/etc/sandbox/chipset-sandbox.json" 2>/dev/null | head -120
echo
echo "=== system-sandbox.json (head) ==="
cat "$S/system/etc/sandbox/system-sandbox.json" 2>/dev/null | head -60
