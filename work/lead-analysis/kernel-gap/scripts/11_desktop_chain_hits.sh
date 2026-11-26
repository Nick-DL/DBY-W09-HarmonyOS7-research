#!/bin/bash
# Desktop-critial H7 binaries and their kernel-facing requirements.
set -u
SYS=/var/tmp/w10sys/system
VEN=/var/tmp/w10mnt-vendor
BI=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/kernel-gap/data
LOG=$OUT/h7-desktop-chain-hits.txt
{
echo "=== H7 system/bin inventory ==="
ls -la "$SYS/bin" | awk '{print $5, $9}' | head -80
echo
echo "=== desktop-chain candidate binaries ==="
for n in samgr foundation render_service composer_host window_manager appspawn launcher \
         scene_board ability_manager_service hdf_devmgr ueventd watchdog_service; do
  f="$SYS/bin/$n"
  if [ -f "$f" ]; then echo "FOUND $f ($(stat -c%s "$f") B)"; else echo "absent $f"; fi
done
echo
echo "=== per-candidate kernel-facing strings ==="
for n in samgr foundation render_service composer_host window_manager appspawn; do
  f="$SYS/bin/$n"; [ -f "$f" ] || continue
  echo "--- $n"
  strings -a "$f" | grep -E '^/dev/|^/proc/|^/sys/|dma_heap|drm|kgsl|mali|binder|watchdog|ashmem|ion$|memfd|hvb|pstore|hungtask|cgroup' | sort -u | head -40
  echo "  DT_NEEDED:"; readelf -d "$f" 2>/dev/null | grep NEEDED | sed 's/.*\[//;s/\]//' | tr '\n' ' '; echo
done
echo
echo "=== libdmabufheap presence / NEEDED references ==="
find "$SYS" "$VEN" -maxdepth 3 -name '*dmabufheap*' -o -name '*ion*' 2>/dev/null | head -20
grep -rla 'libdmabufheap' "$SYS/lib64" "$VEN/lib64" 2>/dev/null | head -12
echo
echo "=== dma_heap path owners (from extraction JSON) ==="
python3 - <<'PY'
import json
p='/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/kernel-gap/data/h7-path-requirements.json'
d=json.load(open(p))['paths']
for path,meta in sorted(d.items()):
    if 'dma_heap' in path:
        print(path, 'count=', meta.get('count'), 'owners=', meta.get('owners'))
PY
echo
echo "=== DBY preinit: binderfs / binder / fuse / watchdog mounts+mknods ==="
grep -nE 'binder|fuse|watchdog|watchdog_service|hvb|dma_heap' "$BI/h7_preinit_v63.c" | head -40
echo
echo "=== SELinux policy max version (DBY source) ==="
sed -n '20,55p' /var/tmp/matepad11-kernel4-reference/security/selinux/include/security.h
echo
echo "=== Lead round reports: kernel-related observations ==="
grep -rhiE 'watchdog|复位|drm|binder|selinux|dma_heap|kgsl|mali|ioctl|ENOENT|EPERM|EINVAL' \
  /mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/reports/H7-ROUND*.md 2>/dev/null | head -60
} > "$LOG" 2>&1
tr -d '\000' < "$LOG" > "${LOG%.txt}-clean.txt"
echo "written $LOG"
