#!/bin/bash
set -u
K=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby4-kernel-reference
echo "=== top level ==="
ls -la "$K" | head -30
echo "=== find depth2 ==="
find "$K" -maxdepth 2 2>/dev/null | head -30
echo "=== size breakdown ==="
du -sh "$K"/* 2>/dev/null | head -20
K2=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby-kernel-reference
echo "=== dby-kernel-reference ==="
ls -la "$K2" | head -20
