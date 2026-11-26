#!/bin/bash
set -u
F=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds62/hilog.txt
wc -c "$F"
echo "=== first printable runs ==="
strings -a "$F" | head -25
echo "=== grep init/boot/param/hook ==="
strings -a "$F" | grep -a -iE 'Init|boot|param|hook|stage' | head -20
echo "=== tail ==="
tail -c 1200 "$F" | tr -c '[:print:]\n' ' '
