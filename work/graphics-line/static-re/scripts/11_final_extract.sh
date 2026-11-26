#!/bin/bash
# task-20: final extraction for the report (maleoon ioctl constants, libdrm consumers).
set -u
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
EV=$P/work/graphics-line/static-re/evidence
SYS=/var/tmp/w10sys/system
VEN=/var/tmp/w10mnt-vendor
{
echo '=== 1) libmaleoon_v300.so all raw ioctl call sites (full context) ==='
aarch64-linux-gnu-objdump -d --no-show-raw-insn "$VEN/lib64/passthrough/libmaleoon_v300.so" 2>/dev/null > /tmp/maleoon.dis
grep -n 'ioctl' /tmp/maleoon.dis | head -20
echo
echo '--- context windows ---'
for ln in $(grep -n 'ioctl@plt\|<ioctl>' /tmp/maleoon.dis | cut -d: -f1 | head -10); do
  echo "...@$ln"; sed -n "$((ln-12)),$((ln))p" /tmp/maleoon.dis
done
echo
echo '=== 2) all H7 libs whose NEEDED contains libdrm (direct consumers) ==='
grep -rla --include='*.so' --include='*.so.*' 'chipset-sdk/libdrm' "$SYS/lib64" "$VEN/lib64" 2>/dev/null | head -10
for f in $(find "$SYS/lib64" "$VEN/lib64" -name '*.so' -o -name '*.so.*' 2>/dev/null | head -3000); do
  if readelf -d "$f" 2>/dev/null | grep -q 'libdrm.so'; then echo "NEEDED-libdrm: $f"; fi
done | head -20
echo
echo '=== 3) H7 libs dlopening libdrm / opening /dev/dri (strings) ==='
grep -rla --include='*.so' --include='*.so.*' '/dev/dri' "$SYS/lib64" "$VEN/lib64" 2>/dev/null | head -20
echo
echo '=== 4) maleoon SONAME + node strings (final) ==='
readelf -d "$VEN/lib64/passthrough/libmaleoon_v300.so" | grep -E 'SONAME|NEEDED'
strings -a "$VEN/lib64/passthrough/libmaleoon_v300.so" | grep -aE '^/dev/|hvgr|maleoon' | sort -u
echo
echo '=== 5) composer VDI custom ioctl magic sample (Huawei DPU?) ==='
python3 - <<'PY'
import json
p='/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/static-re/evidence/05-ioctl-sites.json'
d=json.load(open(p))
for lib in d:
    if 'composer_vdi' in lib['lib']:
        print('lib:', lib['lib'])
        seen=set()
        for s in lib.get('sites',[]):
            key=(s['cmd'], s['func'])
            if key in seen: continue
            seen.add(key)
            print(f"  {s['cmd']}  {s['class'][:80]:80s} func={s['func']}")
        print('site count:', len(lib.get('sites',[])))
PY
} > "$EV/11-maleoon-ioctl-final.txt" 2>&1
echo "wrote $EV/11-maleoon-ioctl-final.txt"
wc -l "$EV/11-maleoon-ioctl-final.txt"
