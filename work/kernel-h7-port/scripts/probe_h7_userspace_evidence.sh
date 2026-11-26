#!/bin/bash
# Read-only userspace evidence for the DBY/H7 kernel-interface gap table.
# Extracts a few donor files from the H7 EROFS image and scans them for the
# ioctl constants / device paths that require kernel support.
set -e
IMG=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/wki-w10/W10-base/system.img
OUT=/var/tmp/wki-probe
mkdir -p "$OUT"
extract_one() {
  local n="$1" p="$2"
  rm -rf "$OUT/$n"
  if fsck.erofs --extract="$OUT/$n" --path="$p" "$IMG" >"/tmp/erofs-$n.log" 2>&1; then
    echo "ok   $p -> $OUT/$n ($(stat -c%s "$OUT/$n" 2>/dev/null || echo dir) bytes)"
  else
    echo "FAIL $p"; tail -2 "/tmp/erofs-$n.log"
  fi
}
extract_one libipc /system/lib64/libipc.dylib.so
extract_one libipc_single /system/lib64/platformsdk/libipc_single.z.so
for f in libipc libipc_single code_sign_lib fsverity_lib; do
  [ -f "$OUT/$f" ] || { echo "skip $f (not extracted)"; continue; }
  aarch64-linux-gnu-objdump -d --no-show-raw-insn "$OUT/$f" > "/tmp/$f.dis" 2>/dev/null
  echo "=== $f: ioctl call sites with preceding movk immediates ==="
  python3 - "/tmp/$f.dis" <<'PYEOF'
import re, sys
lines = open(sys.argv[1]).read().splitlines()
# collect immediate values loaded into registers in the 10 insns before each call
for i, l in enumerate(lines):
    m = re.search(r'bl\s+[0-9a-f]+ <(\w*ioctl\w*)@plt>', l)
    if not m:
        continue
    vals = {}
    for j in range(max(0, i-12), i):
        mm = re.search(r'(mov|movz|movk)\s+(w\d+), #(0x[0-9a-f]+)', lines[j])
        if mm:
            reg, val = mm.group(2), int(mm.group(3), 16)
            shift = re.search(r'lsl #(\d+)', lines[j])
            if mm.group(1) == 'movk' and shift:
                vals[reg] = vals.get(reg, 0) | (val << int(shift.group(1)))
            else:
                vals[reg] = val
    consts = [hex((r, v)) for r, v in vals.items() if v > 0xffff]
    print('  call at', l.strip().split(':')[0], 'regs:', consts if consts else 'no-wide-immediate')
PYEOF
done
echo "=== known ioctl ABI constants (for comparison) ==="
python3 - <<'PYEOF'
# _IOC(dir,type,nr,size); dir: 1=write,2=read,3=rw
def ioc(d, t, nr, size):
    return hex((d << 30) | (size << 16) | (ord(t) << 8) | nr)
print('FS_IOC_ENABLE_VERITY  0x40806685 (given by Samsung A9 log)')
print('FS_IOC_ENABLE_CODE_SIGN', ioc(1, 'f', 200, 128))
print('BINDER_GET_SENDER_INFO', ioc(3, 'b', 32, 40))
print('BINDER_GET_ACCESS_TOKEN', ioc(3, 'b', 31, 32))
print('BINDER_FEATURE_SET', ioc(3, 'b', 30, 8))
PYEOF
