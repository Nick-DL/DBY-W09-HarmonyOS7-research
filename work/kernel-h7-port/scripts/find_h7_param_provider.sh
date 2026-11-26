#!/bin/bash
# Resolve which H7 library actually provides InitParamWorkSpace and whether that
# provider uses a kernel device or tmpfs files.
set -u
ROOT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
OUT=/var/tmp/wki-probe
IMG=$ROOT/work/wki-w10/W10-base/system.img
INIT=$OUT/initbin
echo '=== init DT_NEEDED ==='
readelf -d "$INIT" 2>/dev/null | grep NEEDED
echo
echo '=== candidate provider libs: export InitParamWorkSpace? ==='
cands=(
  /system/lib64/chipset-sdk-sp/libbegetutil.z.so
  /system/lib64/platformsdk/libbegetutil.z.so
  /system/lib64/libbegetutil.z.so
  /system/lib64/chipset-sdk-sp/libsystemparam.z.so
  /system/lib64/platformsdk/libsystemparam.z.so
  /system/lib64/libsystemparam.z.so
  /system/lib64/chipset-sdk-sp/libinit_utils.z.so
  /system/lib64/libinit_utils.z.so
  /system/lib64/chipset-sdk-sp/libinit_stub.z.so
)
for p in "${cands[@]}"; do
  n=$(echo "$p" | tr '/' '_')
  rm -rf "$OUT/$n"
  if ! fsck.erofs --extract="$OUT/$n" --path="$p" "$IMG" >/tmp/erofs-prov.log 2>&1; then
    echo "absent: $p"
    continue
  fi
  size=$(stat -c%s "$OUT/$n")
  export_=$(readelf --dyn-syms "$OUT/$n" 2>/dev/null | grep -E 'GLOBAL.*InitParamWorkSpace' | head -1)
  echo "present: $p ($size bytes) export=[${export_:-none}]"
  if [ -n "$export_" ]; then
    echo "--- strings:"; strings -a "$OUT/$n" | grep -iE '__parameters__|/dev/|param' | head -20
    echo "--- symbols:"; readelf --dyn-syms "$OUT/$n" 2>/dev/null | grep -iE 'Workspace|SharedMem|Param' | head -20
    echo "--- imports:"; readelf --dyn-syms "$OUT/$n" 2>/dev/null | grep ' UND ' | grep -iE 'mmap|open|ioctl|ftruncate|memfd' | head -20
    aarch64-linux-gnu-objdump -d --no-show-raw-insn "$OUT/$n" > /tmp/provider.dis 2>/dev/null
    python3 - /tmp/provider.dis <<'PYEOF'
import re, sys
lines = open(sys.argv[1], errors='replace').read().splitlines()
found = 0
for i, l in enumerate(lines):
    if re.search(r'bl\s+[0-9a-f]+ <ioctl@plt>', l):
        vals = {}
        for j in range(max(0, i - 14), i):
            m = re.search(r'\b(mov|movz|movk)\s+(w\d+|x\d+), #(0x[0-9a-f]+)', lines[j])
            if not m: continue
            reg, val = m.group(2), int(m.group(3), 16)
            sh = re.search(r'lsl #(\d+)', lines[j])
            if m.group(1) == 'movk' and sh: vals[reg] = vals.get(reg, 0) | (val << int(sh.group(1)))
            else: vals[reg] = val
        print(' ioctl@', l.strip().split(':')[0], {r: hex(v) for r, v in vals.items() if v})
        found += 1
        if found > 15: break
print(' ioctl call sites:', found)
PYEOF
  fi
done
