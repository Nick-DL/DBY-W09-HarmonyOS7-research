#!/bin/bash
set -u
SYS=/var/tmp/w10sys/system
CHIP=/var/tmp/w10mnt-chip_prod
VEND=/var/tmp/w10mnt-vendor
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/desktop-chain/raw
mkdir -p "$OUT"

echo "=== W10 donor root layout ==="
ls -la /var/tmp/w10sys | head -25
echo
echo "=== passwd/group locations ==="
for p in /var/tmp/w10sys/etc/passwd /var/tmp/w10sys/etc/group \
         "$SYS/etc/passwd" "$SYS/etc/group" "$SYS/etc/passwd.dac" "$SYS/etc/group.dac"; do
  if [ -e "$p" ]; then echo "EXIST $p $(stat -c %s "$p")"; else echo "MISS  $p"; fi
done
echo
echo "=== HDF-related donor files ==="
echo "-- .hcb configs:"
find /var/tmp/w10sys "$CHIP" "$VEND" -name '*.hcb' 2>/dev/null | head -40
echo "-- display composer/buffer VDI libs:"
find /var/tmp/w10sys "$CHIP" "$VEND" -name 'libdisplay_*' 2>/dev/null | head -30
echo "-- hdf_devhost / hdf_devmgr binaries:"
find /var/tmp/w10sys "$CHIP" "$VEND" -name 'hdf_*' -type f 2>/dev/null | head -30
echo
echo "=== HDF device nodes referenced in hdf_devmgr/hdf_devhost strings ==="
for b in "$SYS/bin/hdf_devmgr" "$CHIP/bin/hdf_devhost" "$SYS/bin/hdf_devhost"; do
  if [ -f "$b" ]; then
    echo "-- $b"
    strings -n 5 "$b" 2>/dev/null | grep -aE '/dev/|/sys/|/proc/|hdf|kevent|dev_mgr|params' | sort -u | head -60
  fi
done
echo
echo "=== H7 init strings: passwd/group/uid resolution + SERVICE_ATTR ==="
strings -n 4 "$SYS/bin/init" 2>/dev/null | grep -aE 'passwd|/etc/group|uid|gid|GetUserId|GetGroupId|attr|invalid service|IsServiceInvalid|pathArgs' | sort -u | head -80
echo
echo "=== kernel configs HDF check ==="
for f in /mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/baseline-20261107/kernel.config \
         /mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/baseline-20261107/source-normalized.config \
         /mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/baseline-20261107/source4-normalized.config; do
  echo "-- $f"
  grep -aiE 'HDF|HUAWEI_HDF|DRIVER_HDF' "$f" 2>/dev/null | head -10
done
echo
echo "=== DBY 4.0 kernel tree: hdf mentions (git tree) ==="
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby4-kernel-reference 2>/dev/null && \
  git ls-tree -r --name-only HEAD 2>/dev/null | grep -i hdf | head -20 || echo "git tree unavailable"
