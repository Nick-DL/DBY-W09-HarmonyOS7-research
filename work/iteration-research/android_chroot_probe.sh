#!/system/bin/sh
# Feasibility probe: can we run H7 userland inside Android (no reboot) via chroot?
echo "=== whoami/caps ==="
id
cat /proc/sys/kernel/cap_last_cap 2>/dev/null
echo "=== selinux ==="
cat /sys/fs/selinux/enforce 2>/dev/null
cat /proc/self/attr/current 2>/dev/null
echo "=== namespaces/unshare tool ==="
ls /proc/self/ns 2>/dev/null
which unshare nsenter toybox losetup mount 2>/dev/null
echo "=== loop devices ==="
ls -l /dev/block/loop0 /dev/block/loop1 /dev/block/loop-control 2>&1 | head
ls /dev/loop* 2>/dev/null | head
echo "=== binderfs mounts ==="
mount 2>/dev/null | grep -i binder
ls -l /dev/binderfs 2>/dev/null | head -5
cat /proc/filesystems | grep -E 'binder|erofs|overlay|f2fs'
echo "=== device nodes dri ==="
ls -l /dev/dri 2>/dev/null | head
echo "=== data payload store ==="
ls -l /data/h7-port-test-store/ 2>/dev/null | head -12
echo "=== try losetup via busybox/toybox ==="
losetup -f 2>&1 | head -2
echo "=== try a private mount namespace with unshare if available ==="
unshare -m true 2>&1 | head -3
echo "PROBE-DONE"
