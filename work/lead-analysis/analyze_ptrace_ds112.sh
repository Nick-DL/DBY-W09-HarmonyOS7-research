#!/bin/bash
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/graphics-line-ds112
L=$D/ptrace.log
echo "=== total ==="; wc -l "$L"
echo "=== last 40 lines ==="; tail -40 "$L"
echo
echo "=== last 30 PATH entries ==="
grep '^PATH' "$L" | tail -30
echo
echo "=== unique path count ==="
grep '^PATH' "$L" | awk '{print $2}' | sort -u | wc -l
echo "=== last E lines (entry) ==="
grep '^E ' "$L" | tail -20
