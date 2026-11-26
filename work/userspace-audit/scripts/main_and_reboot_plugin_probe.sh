#!/bin/bash
set -u
E=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/elf
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit
O=$D/evidence/init-re
echo "=== init defined symbols containing Param/WorkSpace ==="
readelf -sW "$E/system/bin/init" | grep -E 'Param|WorkSpace' | grep -v UND | head -20
echo
echo "=== init UND symbols containing Param/WorkSpace (imports) ==="
readelf -sW "$E/system/bin/init" | grep -E 'Param|WorkSpace' | grep UND | head -20
echo
echo "=== full main 0x64c80-0x65000 ==="
llvm-objdump -d --no-show-raw-insn --start-address=0x64c80 --stop-address=0x64e20 "$E/system/bin/init" > "$O/init-main-full.txt" 2>/dev/null
cat "$O/init-main-full.txt"
echo
echo "=== reboot plugin strings (panic/reboot/bbox/sreason) ==="
for f in "$E/system/lib64/init/reboot/"*.so; do
  echo "--- $f"
  strings -a -n 4 "$f" | grep -iE 'panic|reboot|bbox|sreason|mreason|/dev/|sys\.boot|reason|command|Register' | head -40
done
