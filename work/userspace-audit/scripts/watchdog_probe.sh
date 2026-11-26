#!/bin/bash
set -u
E=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/elf
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit
O=$D/evidence/init-re
echo "=== autorun plugin strings: watchdog/reboot/panic/dev ==="
for f in "$E/system/lib64/init/autorun/"*.so; do
  echo "--- $(basename "$f")"
  strings -a -n 4 "$f" | grep -iE '/dev/|watchdog|wdt|kick|reboot|panic|bbox|bootstage|InitModule|register' | head -30
done 2>/dev/null | head -300
echo
echo "=== which plugins reference /dev/watchdog or WDIOC ==="
for f in $(find "$E/system/lib64/init" -name '*.so'); do
  if strings -a "$f" | grep -qiE 'watchdog|/dev/wdt|WDIOC|kick'; then
    echo "HIT $(basename "$f")"
    strings -a "$f" | grep -iE 'watchdog|/dev/wdt|WDIOC|kick|/dev/' | head -12
  fi
done
echo
echo "=== init strings: watchdog/kick ==="
strings -a -n 4 "$E/system/bin/init" "$E/ramdisk/bin/init_early" | grep -iE 'watchdog|kickdog|wdt|/dev/watchdog' | head -30
