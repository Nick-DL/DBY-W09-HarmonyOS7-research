#!/bin/bash
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/graphics-line-ds111
L=$D/ptrace.log
echo "=== total lines ==="; wc -l "$L"
echo "=== last 60 ==="; tail -60 "$L"
echo "=== entry histogram (E lines) ==="
grep -c '^E ' "$L" || true
grep '^E ' "$L" | awk '{print $2}' | sort -n | uniq -c | sort -rn | head -25
