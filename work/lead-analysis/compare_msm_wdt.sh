#!/bin/bash
set -u
for f in \
 "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds43/43kmsg.txt" \
 "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds52/h7-kmsg-ds.txt" ; do
  echo "############ $f"
  for pat in "msm_watchdog" "wdog_bite" "bite" "pet" "hwbootfail" "bootfail" "pm8150b" "power_watchdog" "hw_shutdown"; do
    echo "-- $pat: $(grep -a -c "$pat" "$f" 2>/dev/null)"
  done
  echo "-- first bite lines:"
  grep -a -n "bite" "$f" 2>/dev/null | head -5
  echo "-- msm_watchdog lines:"
  grep -a "msm_watchdog" "$f" 2>/dev/null | head -8
done
