#!/system/bin/sh
# Feasibility probe 4: H7 samgr inside Android chroot with tmpfs /dev + private binderfs,
# all inside a private mount namespace (unshare -m) so cleanup is automatic.
set -x
LAB=/data/h7-lab
SYSIMG=/data/h7-port-test-store/system.img
echo "=== unshare help (toybox) ==="
unshare --help 2>&1 | head -20
echo "=== check mknod capability on /data ==="
touch $LAB 2>/dev/null
mknod /data/h7-mknod-test c 1 3 2>&1 && echo MKNOD-OK && rm -f /data/h7-mknod-test
