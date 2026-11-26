#!/bin/bash
set -u
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit
python3 "$D/scripts/callsite_ctx.py" \
  system/lib64/platformsdk/libipc_single.z.so \
  system/lib64/libipc.dylib.so \
  system/lib64/libdbinder.z.so \
  system/lib64/chipset-sdk-sp/libhdf_utils.z.so \
  system/bin/appspawn \
  system/bin/key_enable \
  system/lib64/libkey_enable.z.so \
  system/bin/ueventd \
  > "$D/evidence/callsite-context-ipc.txt" 2>&1
echo "saved $(wc -l < "$D/evidence/callsite-context-ipc.txt") lines"
echo "=== init .ko strings ==="
strings -a -n 5 "$D/elf/system/bin/init" | grep -iE '\.ko$|\.ko\b|finit_module|keyctl|insmod|module' | head -30
echo "=== init token/sandbox strings ==="
strings -a -n 6 "$D/elf/system/bin/init" | grep -iE 'token|seccomp|sandbox|hvb|dm-verity|hmfs|hyperhold|metacrypt|bbox|dma_heap|dma_reclaim|xpm|encaps' | head -60
