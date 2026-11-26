#!/bin/bash
set -u
F=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7/h7_preinit_v46.c
grep -n 'mount sysfs\|mount proc\|mount cache\|sysfs' "$F" | head -20
echo "---- around _start start ----"
sed -n '/void _start(void)/,+40p' "$F" | head -50
