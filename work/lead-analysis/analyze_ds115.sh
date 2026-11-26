#!/bin/bash
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/graphics-line-ds115
L=$D/ptrace.log
echo "=== total ==="; wc -l "$L"
echo "=== SKIP count ==="; grep -a -c '^SKIP' "$L" || true
echo "=== last 8 SKIP ==="; grep -a '^SKIP' "$L" | tail -8
echo "=== last 10 lines ==="; tail -10 "$L"
echo "=== last 12 PATH ==="; grep -a '^PATH ' "$L" | tail -12
