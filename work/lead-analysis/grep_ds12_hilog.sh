#!/bin/bash
set -u
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds12
for pat in 'startup_failed' 'system reboot' 'ExecReboot' 'load_policy' 'reboot_cmd' 'AddRebootCmd' 'reboot'; do
  echo "=== $pat"
  grep -a -o -E ".{0,60}${pat}.{0,140}" "$D/hilog.bin" 2>/dev/null | head -8
done
