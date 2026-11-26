#!/system/bin/sh
set -eu
# Must be invoked after unshare -m and private_mount_exec.
root=/data/h7-port-test-store
mkdir -p "$root/mount-cust"
mount -t erofs -o ro,loop "$root/cust.img" "$root/mount-cust"
trap 'umount /data/h7-port-test-store/mount-cust' EXIT
echo H7_EROFS_MOUNT_OK
ls -l "$root/mount-cust"
find "$root/mount-cust/etc" -type f | head -5
echo H7_EROFS_READ_OK
