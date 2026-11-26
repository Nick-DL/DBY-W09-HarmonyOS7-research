#!/bin/bash
# Final evidence pass: DBY drivers for H7-specific nodes, H7 critical lib requirements.
set -u
K=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/current-kallsyms.txt
SRC=/var/tmp/matepad11-kernel4-reference
SYS=/var/tmp/w10sys/system
VEN=/var/tmp/w10mnt-vendor
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/kernel-gap/data
LOG=$OUT/final-crosscheck.txt
{
echo '=== DBY kernel symbols: H7-expected Huawei-specific nodes ==='
for pat in 'hguard' 'hw_hungtask|hungtask' 'dsm' 'dubai' 'input_mt_wrapper' 'ts_aft' 'pids' \
           'mali' 'kgsl' 'drm' 'dma_heap' 'security_info' 'boot_partition' 'oeminfo' 'bbox'; do
  echo "--- /$pat/"; grep -iE "$pat" "$K" 2>/dev/null | awk '{print $3}' | head -8 | tr '\n' ' '; echo
done
echo
echo '=== DBY source: H7-specific driver presence ==='
for pat in 'hguard' 'input_mt_wrapper' 'ts_aft' 'dsm' 'dubai' 'security_info' 'oeminfo' 'bbox' 'hvb'; do
  echo "--- $pat"
  grep -rIl --include='*.c' --include='*.h' -i "$pat" "$SRC/drivers/huawei_platform" "$SRC/drivers/platform/msm" 2>/dev/null | sed "s#$SRC/##" | head -5
done
echo
echo '=== H7 critical libs: kernel-facing strings ==='
for f in "$SYS/lib64/librender_service.z.so" "$SYS/lib64/librender_service_base.z.so" \
         "$SYS/lib64/libsamgr_common.z.so" "$SYS/lib64/libsamgr_proxy.z.so" \
         "$SYS/lib64/libappspawn_common.z.so" "$SYS/bin/sa_main"; do
  [ -f "$f" ] || { echo "absent $f"; continue; }
  echo "--- $(basename "$f")"
  strings -a "$f" | grep -E '^/dev/|^/sys/|^/proc/|drm|mali|kgsl|dma_heap|/dev/ion|binder|hguard|hungtask|memcg|cpuset|pids|fscrypt|hmfs|ashmem' | sort -u | head -30
done
echo
echo '=== H7 HDF input / touch / display adapters ==='
find "$SYS/lib64" "$VEN/lib64" -maxdepth 3 \( -name '*hdi_input*' -o -name '*hw_touchscreen*' -o -name '*display_composer*' -o -name '*display_buffer*' -o -name '*hdi_display*' \) 2>/dev/null | head -20
echo
echo '=== H7 generic HDF input udriver node expectations ==='
for f in $(find "$SYS/lib64" "$VEN/lib64" -maxdepth 3 -name '*hdi_input*' 2>/dev/null | head -3); do
  echo "--- $f"; strings -a "$f" | grep -E '^/dev/|input|event' | head -15
done
echo
echo '=== H7 hmfs usage strings / ioctls ==='
grep -rhoaE 'hmfs[A-Za-z0-9_./-]*' "$SYS/bin" "$SYS/lib64" 2>/dev/null | sort | uniq -c | sort -rn | head -15
grep -rhoaE '/proc/fs/hmfs[A-Za-z0-9_./-]*|/sys/fs/hmfs[A-Za-z0-9_./-]*' "$SYS" "$VEN" 2>/dev/null | sort | uniq -c | head
echo
echo '=== H7 GPU stack references (mali/kgsl/mesa/GL) ==='
grep -rla 'libmali' "$SYS/lib64" "$VEN/lib64" 2>/dev/null | head -8
grep -rla 'kgsl' "$SYS/lib64" "$VEN/lib64" 2>/dev/null | head -8
ls "$VEN/lib64" | grep -iE 'mali|gpu|kgsl|vulkan|GLES' | head -15
echo
echo '=== H7 cgroup path owners ==='
python3 - <<'PY'
import json
p='/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/kernel-gap/data/h7-path-requirements.json'
d=json.load(open(p))['paths']
for prefix in ('/dev/memcg','/dev/pids','/dev/devices','/dev/cpuset','/dev/cpuctl','/dev/frz','/dev/blkio'):
    ent=[(k,v) for k,v in d.items() if k.startswith(prefix)]
    if not ent: continue
    owners=set()
    for k,v in ent: owners.update(v.get('owners',[]))
    print(prefix, 'paths=', len(ent), 'owners=', sorted(owners)[:8])
PY
echo
echo '=== DBY config corrections for authoritative fs/driver facts ==='
grep -E 'CONFIG_HW_F2FS_FS|CONFIG_HMDFS_FS|CONFIG_ASHMEM|CONFIG_PSI|CONFIG_ION' /mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/baseline-20261107/kernel.config
} > "$LOG" 2>&1
tr -d '\000' < "$LOG" > "${LOG%.txt}-clean.txt"
echo "written $LOG"
