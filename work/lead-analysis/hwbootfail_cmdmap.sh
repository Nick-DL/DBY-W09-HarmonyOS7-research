#!/bin/bash
set -u
K=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby4-kernel-reference
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/kernel-src
git -C "$K" show HEAD:include/chipset_common/hwbootfail/chipsets/common/bootfail_common.h > "$OUT/hwbootfail_common_api.h" 2>/dev/null
echo "=== ioctl cmd definitions in bootfail_common.h ==="
grep -n 'IOCTL\|_IOW\|_IOR\|_IO(\|MAGIC' "$OUT/hwbootfail_common_api.h" | head -50
echo
echo "=== who calls adapter reboot ==="
git -C "$K" grep -n 'sys_ctl.reboot\|->reboot\|process_bootfail\|ProcessBootfail' HEAD -- 'kernel/hwbootfail/*' 'include/chipset_common/hwbootfail/*' 2>/dev/null | head -30
echo
echo "=== dispatch table in bootfail_common.c (ioctl switch) ==="
grep -n 'case ' "$OUT/hwbootfail_common_full.c" | head -40
