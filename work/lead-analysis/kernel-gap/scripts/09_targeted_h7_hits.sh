#!/bin/bash
# Targeted second pass: names/behaviours H7 expects from the kernel.
set -u
SYS=/var/tmp/w10sys/system
VEN=/var/tmp/w10mnt-vendor
CHIP=/var/tmp/w10mnt-chip_prod
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/kernel-gap/data
LOG="$OUT/h7-targeted-hits.txt"
{
echo "=== 1) cgroup expectations (paths + mounts) ==="
grep -rhoaE '/dev/(memcg|cpuctl|cpuset|pids|devices|blkio|frz|cgroup|freezer|cpuacct|schedtune|bpf)[A-Za-z0-9_./-]*' "$SYS" "$VEN" "$CHIP" 2>/dev/null | sort | uniq -c | sort -rn | head -30
echo '--- mount("cgroup...") strings in init/others ---'
grep -rhoaE 'cgroup(2)?[^"]{0,40}' "$SYS/bin/init" 2>/dev/null | sort -u | head -20
grep -rhoaE 'mount[^"]{0,60}cgroup[^"]{0,60}' "$SYS/bin/init" 2>/dev/null | head -10
echo
echo "=== 2) watchdog nodes expected by H7 watchdog_service / init ==="
ls -la "$SYS/bin" | grep -i watchdog
for f in "$SYS/bin/watchdog_service" "$SYS/bin/init"; do
  [ -f "$f" ] || continue
  echo "--- $f strings:"
  strings -a "$f" | grep -iE 'watchdog|kpwd|hguard|hungtask|power_watchdog|shutdown_wdt' | head -25
done
echo '--- all H7 binaries referencing power_watchdog/hw_shutdown_watchdog ---'
grep -rla 'power_watchdog' "$SYS/bin" "$SYS/lib64" "$VEN/bin" "$VEN/lib64" 2>/dev/null | head -10
grep -rla 'hw_shutdown_watchdog' "$SYS/bin" "$SYS/lib64" "$VEN/bin" "$VEN/lib64" 2>/dev/null | head -10
echo '--- hungtask/userlist refs ---'
grep -rhoaE '/(sys/kernel|proc)/[A-Za-z0-9_./-]*hungtask[A-Za-z0-9_./-]*' "$SYS" "$VEN" "$CHIP" 2>/dev/null | sort | uniq -c | head
echo
echo "=== 3) PSI / pressure files ==="
grep -rhoaE '/proc/pressure[A-Za-z0-9_./-]*' "$SYS" "$VEN" "$CHIP" 2>/dev/null | sort | uniq -c | head -10
grep -rla '/proc/pressure' "$SYS/bin" "$SYS/lib64" 2>/dev/null | head -8
echo
echo "=== 4) dma_heap usage: which libs, which heap names ==="
grep -rla 'dma_heap' "$SYS/bin" "$SYS/lib64" "$VEN/bin" "$VEN/lib64" 2>/dev/null | head -20
echo '--- heap names requested ---'
grep -rhoaE '/dev/dma_heap/[A-Za-z0-9_.-]+' "$SYS" "$VEN" "$CHIP" 2>/dev/null | sort | uniq -c | sort -rn | head -30
echo '--- libdmabufheap / ion strings ---'
for f in $(grep -rla 'dma_heap' "$SYS/lib64" "$VEN/lib64" 2>/dev/null | head -6); do
  echo "  [$f]"; strings -a "$f" | grep -iE 'dma_heap|/dev/ion|DMA_HEAP|ion' | head -8
done
echo
echo "=== 5) hvb / pstore / pmsg / fuse / memfd/ashmem refs ==="
for t in hvb pstore pmsg0 fuse ashmem memfd; do
  echo "--- token: $t"
  grep -rhoaE "/dev/[A-Za-z0-9_.*/-]*${t}[A-Za-z0-9_.*/-]*|/sys/fs/${t}[A-Za-z0-9_./-]*|/proc/${t}[A-Za-z0-9_./-]*" "$SYS" "$VEN" 2>/dev/null | sort | uniq -c | sort -rn | head -5
done
echo
echo "=== 6) display / GPU node usage in H7 composer/render libs ==="
ls "$SYS/lib64" | grep -iE 'display_composer|hwdisplay|displayengine|render_service|memmgrservice|drm' | head -20
for f in "$SYS/lib64/libdisplay_composer_vdi_impl.z.so" "$SYS/lib64/libhwdisplay_driver.z.so"; do
  [ -f "$f" ] || continue
  echo "--- $f"; strings -a "$f" | grep -E '^/dev/|drm|mali|kgsl|dpu|gfx' | head -25
done
echo
echo "=== 7) HDF hcb kernel node references (chip_prod) ==="
HDF=$(find "$CHIP" -name 'hdf_default.hcb' 2>/dev/null | head -1)
echo "hcb: $HDF"
[ -f "$HDF" ] && head -c 2000 "$HDF" | strings | head -40
echo
echo "=== 8) init_global_key / fscrypt / keyring expectations ==="
grep -rhoaE 'init_global_key|keyctl[^" ]*|/proc/keys|fscrypt[^" ]*' "$SYS/bin" 2>/dev/null | sort | uniq -c | sort -rn | head -10
} > "$LOG" 2>&1
echo "written: $LOG"
wc -l "$LOG"
