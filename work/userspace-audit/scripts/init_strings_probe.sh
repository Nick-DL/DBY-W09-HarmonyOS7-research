#!/bin/bash
set -u
E=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/elf
O=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/evidence/init-re
mkdir -p "$O"
echo "=== init exported FUNC symbols (names only, filtered) ==="
readelf -sW "$E/system/bin/init" 2>/dev/null | awk '$4=="FUNC" && $7!="UND" {print $2, $8}' | sort > "$O/init-func-syms.txt"
wc -l "$O/init-func-syms.txt"
grep -iE 'param|second|fstab|selinux|reboot|boot|uevent|service|startup|mount|job|cmd|log|stage|init' "$O/init-func-syms.txt" | head -80
echo
echo "=== all startup_failed strings in init-family ELFs ==="
for f in "$E/system/bin/init" "$E/ramdisk/bin/init_early" $(find "$E/system/lib64/init" -type f) $(find "$E/elf" -name 'libbeget*' 2>/dev/null); do
  [ -e "$f" ] || continue
  hits=$(strings -a -n 6 "$f" | grep -n 'startup_failed')
  if [ -n "$hits" ]; then
    echo "--- $(basename "$f")"
    echo "$hits"
  fi
done
echo
echo "=== init: strings of interest with offsets ==="
strings -a -t x -n 5 "$E/system/bin/init" | grep -iE 'startup_failed|system reboot|__parameters__|param service|Load Security|InitParamService|second stage|firststage|init_firststage|init_secondstage|selinux|sepolicy|precompiled_sepolicy|fstab|ExecReboot|/dev/kmsg|/dev/bbox|bbox' | head -100
