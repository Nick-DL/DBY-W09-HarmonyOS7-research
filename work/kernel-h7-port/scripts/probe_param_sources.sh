#!/bin/bash
# Probe local trees and network for the OpenHarmony param driver sources.
set -u
SRC=/var/tmp/matepad11-kernel4-reference
ROOT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
echo '=== DBY source: param remnants ==='
grep -rn '__parameters__\|InitParamWorkSpace\|param_ioctl' "$SRC/drivers" "$SRC/include" 2>/dev/null | head -10
ls "$SRC/drivers/char/param" 2>/dev/null || echo 'NO drivers/char/param in DBY source'
echo
echo '=== local project trees that may contain param driver ==='
for d in "$ROOT/work/hmos2sweet-reference" "$ROOT/work/refs" "$ROOT/work/openharmony-init-reference"; do
  [ -e "$d" ] && echo "--- $d"; find "$d" -maxdepth 4 \( -iname '*param*' -o -iname '*beget*' \) 2>/dev/null | head -15
done
echo
echo '=== H7 userspace evidence: /dev/__parameters__ and param symbols ==='
strings -a /var/tmp/wki-probe/initbin 2>/dev/null | grep -E '__parameters__|param' | head -20
echo '--- libbegetutil (wki-selected) ---'
B="$ROOT/work/wki-selected/system_system_lib64_chipset-sdk-sp_libbegetutil.z.so"
[ -f "$B" ] && { ls -la "$B"; strings -a "$B" | grep -E '__parameters__|param|Param' | head -30; }
echo
echo '=== network: gitee/github reachability ==='
for u in https://gitee.com https://gitee.com/openharmony/kernel_linux_5.10 https://github.com https://raw.githubusercontent.com; do
  code=$(timeout 12 curl -s -o /dev/null -w '%{http_code}' "$u" 2>/dev/null)
  echo "$u -> ${code:-timeout}"
done
