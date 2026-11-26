#!/bin/bash
# Extract selected donor files from the H7 system EROFS image (read-only, no loop
# mount). Used only to gather userspace evidence for kernel interface gaps.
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
extract_one dsmm /system/bin/dsmm
extract_one initbin /system/bin/init
extract_one code_sign_lib /system/lib64/libcode_sign_utils.z.so
extract_one fsverity_lib /system/lib64/libfsverity_utils.z.so
extract_one libdbinder /system/lib64/libdbinder.z.so
extract_one libipc /system/lib64/libipc.dylib.so
extract_one libipc_single /system/lib64/platformsdk/libipc_single.z.so
extract_one initcfg /system/etc/init.cfg
