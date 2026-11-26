#!/bin/bash
set -u
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/graphics-line-ds98
echo "=== FTSTATUS ==="
cat "$D/ftrace-probe-status.txt" 2>/dev/null
echo
echo "=== FTLAST ==="
cat "$D/ftrace-last.txt" 2>/dev/null
echo
echo "=== PREINIT ftrace lines ==="
grep -a -E 'ftrace|uprobe|tracefs' "$D/preinit-status.txt" 2>/dev/null | tail -12
echo "=== KMSG tail keywords ==="
grep -a -E 'Oops|BUG:|panic|Call trace|SDE|underrun|fault|hvgr|maleoon' "$D/kmsg-tail.txt" 2>/dev/null | tail -20
