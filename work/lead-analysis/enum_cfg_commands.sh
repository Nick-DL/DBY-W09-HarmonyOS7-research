#!/bin/bash
set -u
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/w10-configs
echo "=== all 'write ' commands in cfg files ==="
grep -r -h -oE '"write +[^"]+"' "$D" 2>/dev/null | sed 's/^"write *//; s/"$//' | sort -u | head -100
echo
echo "=== count:"
grep -r -h -oE '"write +[^"]+"' "$D" 2>/dev/null | wc -l
echo
echo "=== all 'exec ' commands ==="
grep -r -h -oE '"exec +[^"]+"' "$D" 2>/dev/null | sed 's/^"exec *//; s/"$//' | sort -u | head -80
echo
echo "=== all commands mentioning /sys or /proc or /dev ==="
grep -r -h -oE '"[a-z_]+ +[^"]*"/(sys|proc|dev)[^"]*"' "$D" 2>/dev/null | sort -u | head -120
