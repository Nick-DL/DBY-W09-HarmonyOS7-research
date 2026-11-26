#!/bin/bash
# Inspect H7 second-stage init strings for param driver / reboot behaviour.
set -u
f=/var/tmp/w10rd/system/bin/init
[ -f "$f" ] || f=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/wki-selected/system_system_bin_init
echo "using $f"; ls -l "$f"
echo '=== param related ==='
strings -a "$f" | grep -E '__parameters__|/dev/param|param' | head -40
echo '=== reboot / sreason / bbox ==='
strings -a "$f" | grep -iE 'reboot|sreason|bbox|shutdown|panic' | head -50
echo '=== first / second stage markers ==='
strings -a "$f" | grep -E 'second.stage|Start init|firststage|pre-init|init_early' | head -30
echo '=== device nodes opened ==='
strings -a "$f" | grep -E '^/dev/|^/proc/|^/sys/' | sort -u | head -60
