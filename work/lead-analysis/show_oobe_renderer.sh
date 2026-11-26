#!/bin/bash
set -u
R=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/oobe-ui/renderer
echo "=== renderer dir ==="
ls -l "$R" 2>/dev/null | head -20
echo "=== integration dir ==="
ls -l "$R/integration" 2>/dev/null
echo "=== README head ==="
sed -n '1,80p' "$R/README.md" 2>/dev/null
