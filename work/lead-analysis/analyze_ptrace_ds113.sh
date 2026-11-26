#!/bin/bash
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/graphics-line-ds113
L=$D/ptrace.log
echo "=== total ==="; wc -l "$L"
echo "=== last 12 lines ==="; tail -12 "$L"
echo "=== last 40 PATH entries ==="
grep -a '^PATH' "$L" | tail -40
echo "=== MEMFD line ==="
grep -a '^MEMFD' "$L" | head -3
