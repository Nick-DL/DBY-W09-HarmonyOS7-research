#!/bin/bash
# Determine how H7 init uses /dev/__parameters__ and what the H7-c5 boot log
# says right before the reboot.
set -u
ROOT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
INIT=/var/tmp/wki-probe/initbin
echo '=== H7 init strings around __parameters__ ==='
strings -a -t x "$INIT" | grep -E '__parameters__|param_service\.c' | head -10
echo
echo '=== H7 init strings: param-related paths/keys ==='
strings -a "$INIT" | grep -E '^/dev/|PARAM_|persist_param|paramservice|__parameters__' | head -40
echo
echo '=== H7-c5 first stage log tail ==='
tail -60 "$ROOT/outputs/candidate-h7-c5/device-firststage.log" 2>/dev/null
echo
echo '=== H7-c5 log lines mentioning param / reboot / init ==='
grep -aiE 'param|reboot|second.stage|switch_root|init_early|panic' "$ROOT/outputs/candidate-h7-c5/device-firststage.log" 2>/dev/null | tail -40
echo
echo '=== H7-c5 kmsg tail (last 40 lines) ==='
tail -40 "$ROOT/outputs/candidate-h7-c5/device-kmsg3.txt" 2>/dev/null
echo
echo '=== H7-c5 hashes ==='
cat "$ROOT/outputs/candidate-h7-c5/hashes.txt" 2>/dev/null
