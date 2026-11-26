#!/bin/bash
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/h7lab
grep -n '^static [a-z].*(' h7lab.c | head -40
echo "=== line 540 context: preceding static ==="
awk 'NR<=575 && /^static /{last=NR": "$0} NR==575{print last}' h7lab.c
echo "=== line 700 context: preceding static ==="
awk 'NR<=700 && /^static /{last=NR": "$0} NR==700{print last}' h7lab.c
echo "=== setup_lab definition line ==="
grep -n 'static int setup_lab' h7lab.c
