#!/bin/bash
S=/var/tmp/w10sys
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
echo "=== which H7 binaries mention __parameters__ ==="
for d in "$S/system/bin" "$S/system/lib64" "$S/system/lib64/platformsdk"; do
  grep -rla '__parameters__' "$d" 2>/dev/null | head -10
done
echo
echo "=== param_sec_dac / param_service strings ==="
grep -rla 'param_sec_dac' "$S/system" 2>/dev/null | head -10
grep -rla 'param_service\|ParamService\|param_sec_dac' "$S/system/bin" 2>/dev/null | head -10
echo
echo "=== our preinit mentions __parameters__ ==="
grep -n '__parameters__' "$P/work/boot-image/h7/h7_preinit_v116.c" | head -10
echo
echo "=== preinit param-related ==="
grep -n 'param' "$P/work/boot-image/h7/h7_preinit_v116.c" | head -40
