#!/bin/bash
set -u
K=/var/tmp/matepad11-kernel4-reference
C=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/baseline-20261107/kernel.config
NK=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/baseline-20261107/source4-normalized.config
echo "=== running kernel config: HMS/vendor drivers (case-insens) ==="
grep -inE 'hyperhold|metacrypt|bbox|dma_heap|dma_buf|workingset|xpm|encaps|freezer|memcg|zram|zswap|psi|schedtune|uclamp|devfreq|kgsl|iommu|smem|qcom' "$C" | head -80
echo
echo "=== source presence: hyperhold/metacrypt/bbox/workingset/encaps/xpm ==="
for pat in hyperhold metacrypt bbox workingset encaps dma_heap dma-buf; do
  echo "--- $pat"
  find "$K" -maxdepth 3 -iname "*$pat*" 2>/dev/null | head -10
  grep -rln "$pat" "$K/drivers" "$K/fs" "$K/mm" --include='*.c' --include='*.h' --include='Kconfig*' --include='Makefile' 2>/dev/null | head -8
done
echo
echo "=== kconfig option names for these ==="
grep -rn 'config .*\(HYPERHOLD\|METACRYPT\|BBOX\|WORKINGSET\|ENCAPS\|XPM\|DMA_HEAP\)' "$K" --include='Kconfig*' 2>/dev/null | head -30
echo
echo "=== binder current feature set value ==="
grep -rn 'BINDER_CURRENT_FEATURE_SET\|BINDER_FEATURE_' "$K/drivers/android" "$K/include" 2>/dev/null | head -20
echo
echo "=== access_tokenid ioctls / misc device ==="
grep -nE 'struct file_operations|unlocked_ioctl|misc_register|\.name|ACCESS_TOKEN|ioctl|compat_ioctl|read|write' "$K/drivers/accesstokenid/access_tokenid.c" | head -40
sed -n '80,260p' "$K/drivers/accesstokenid/access_tokenid.c"
echo
echo "=== tokenid misc device name ==="
grep -rn 'access_token_id' "$K/drivers/accesstokenid/access_tokenid.c" "$K/include" 2>/dev/null | head
echo
echo "=== /proc/tokenid handling ==="
grep -n 'proc_token' "$K/fs/proc/base.c" | head -10
echo
echo "=== config check for qcom graphics/dma heaps/memcg ==="
grep -nE '^CONFIG_(DMABUF_HEAPS|DMABUF_HEAPS_SYSTEM|DMABUF_HEAPS_CMA|MEMCG|CGROUP_FREEZER|ZRAM|ZRAM_DEDUP|QCOM_KGSL|DRM|FB|ANDROID_BINDERFS|PSI)=' "$C" | head -30
