#!/bin/bash
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
B=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/harness-v2/build/ds125
echo "=== v113 source: replace func refs ==="
grep -n 'replace_platformsdk_links\|plat links\|plat dir' "$H/h7_preinit_v113.c" | head
echo "=== ds125 init strings ==="
strings "$B/init" | grep -a -E 'plat links|plat dir|replace_platformsdk' | head
echo "=== ds125 compiled source check ==="
grep -n 'replace_platformsdk_links' "$B/h7_preinit_ds125.c" | head
echo "=== order around call site ==="
sed -n '1850,1875p' "$B/h7_preinit_ds125.c"
