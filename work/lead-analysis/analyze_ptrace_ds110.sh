#!/bin/bash
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/graphics-line-ds110
L=$D/ptrace.log
echo "=== total lines ==="
wc -l "$L"
echo "=== first 10 ==="
head -10 "$L"
echo "=== last 60 ==="
tail -60 "$L"
echo "=== syscall number histogram (last 400 lines) ==="
tail -400 "$L" | awk '/^SYS/ {print $2}' | sort -n | uniq -c | sort -rn | head -25
