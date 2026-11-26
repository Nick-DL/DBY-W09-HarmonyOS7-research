#!/bin/bash
# Understand the H7 param stack: is /dev/__parameters__ a directory (userspace)
# or a kernel char device (ioctl ABI)?
set -u
ROOT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
OUT=/var/tmp/wki-probe
IMG=$ROOT/work/wki-w10/W10-base/system.img
INIT=$OUT/initbin
DIS=/tmp/init-h7.dis
[ -s "$DIS" ] || aarch64-linux-gnu-objdump -d --no-show-raw-insn "$INIT" > "$DIS"
echo '=== init imports (param-related + file ops) ==='
readelf --dyn-syms "$INIT" 2>/dev/null | grep -E 'UND' | grep -iE 'param|mkdir|stat|open|access|mount|ioctl|read|write' | head -40
echo
echo '=== function @0x68210 (called with x0="/dev/__parameters__/") ==='
aarch64-linux-gnu-objdump -d --no-show-raw-insn --start-address=0x68210 --stop-address=0x68380 "$INIT" | sed -n '5,80p'
echo
echo '=== function @0x686ac ==='
aarch64-linux-gnu-objdump -d --no-show-raw-insn --start-address=0x686ac --stop-address=0x687c0 "$INIT" | sed -n '5,70p'
echo
echo '=== InitParamWorkSpace callers and ops struct around 0x7fa80-0x7fb40 ==='
aarch64-linux-gnu-objdump -d --no-show-raw-insn --start-address=0x7fa60 --stop-address=0x7fb48 "$INIT" | sed -n '5,80p'
echo
echo '=== extract libbegetutil/libsystemparam from system.img ==='
for spec in 'libbegetutil:/system/lib64/chipset-sdk-sp/libbegetutil.z.so' \
            'libsystemparam:/system/lib64/chipset-sdk-sp/libsystemparam.z.so' \
            'libbegetutil2:/system/lib64/libbegetutil.z.so'; do
  n=${spec%%:*}; p=${spec#*:}
  rm -rf "$OUT/$n"
  if fsck.erofs --extract="$OUT/$n" --path="$p" "$IMG" >/tmp/erofs-$n.log 2>&1; then
    echo "ok $p -> $OUT/$n ($(stat -c%s "$OUT/$n") bytes)"
    echo "--- strings:"; strings -a "$OUT/$n" | grep -iE '__parameters__|param_service|param_ioctl|workspace' | head -20
    echo "--- dynsym:"; readelf --dyn-syms "$OUT/$n" 2>/dev/null | grep -iE 'Param|ioctl' | head -25
  else
    echo "FAIL $p"; tail -2 /tmp/erofs-$n.log
  fi
done
