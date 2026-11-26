#!/system/bin/sh
echo "=== huawei_charger shutdown_watchdog attr ==="
D=/sys/devices/platform/qcom,huawei_charger
ls -l "$D" 2>/dev/null | head -40
echo "-- shutdown_watchdog = $(cat $D/shutdown_watchdog 2>/dev/null)"
echo "-- all watchdog-ish attrs:"
ls "$D" 2>/dev/null | grep -i -E "wdt|watchdog|wd" 
for f in "$D"/*watchdog* "$D"/*wd*; do
  [ -e "$f" ] && echo "$f = $(cat $f 2>/dev/null)"
done
echo "=== power_watchdog misc driver attrs? ==="
ls -l /sys/devices/virtual/misc/power_watchdog/ 2>/dev/null
