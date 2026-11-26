#!/bin/bash
F=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/lab-p1/trace-samgr.log
echo "=== size/lines ==="
wc -l "$F"
echo "=== last 120 lines (printable) ==="
tail -c 200000 "$F" | tr -d '\000' | tail -120
echo
echo "=== interesting tail markers ==="
tr -d '\000' < "$F" | grep -aE 'exit|execve|signal|child status|path:' | tail -40
