#!/bin/bash
set -u
BASE=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/wki-w10/W10-base
echo "=== wsl erofs support ==="
grep -i erofs /proc/filesystems || echo "no erofs in /proc/filesystems"
ls /dev/loop* 2>/dev/null | head -5 || echo "no loop devices"
echo "=== try loop mount system.img ro ==="
mkdir -p /var/tmp/h7-abi-audit/mnt-system
if mount -t erofs -o loop,ro "$BASE/system.img" /var/tmp/h7-abi-audit/mnt-system 2>/tmp/erofs_mount_err.txt; then
  echo "MOUNT_OK"
  ls /var/tmp/h7-abi-audit/mnt-system | head
  sha256sum /var/tmp/h7-abi-audit/mnt-system/system/bin/init
else
  echo "MOUNT_FAIL"; cat /tmp/erofs_mount_err.txt
fi
