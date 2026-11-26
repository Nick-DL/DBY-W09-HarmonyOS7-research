#!/bin/bash
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
R=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/oobe-ui/renderer
echo "=== preinit /dev /usr/dev mounts ==="
grep -n 'usr/dev\|"/dev"' "$H/h7_preinit_v93.c" | head -25
echo "=== oobe scan path ==="
grep -n 'input\|event' "$R/oobe_ui.h" | head -25
