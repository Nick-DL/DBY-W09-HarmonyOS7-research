#!/system/bin/sh
set -eu
root=/data/h7-port-test-store
mkdir -p "$root/mount-system"
mount -t erofs -o ro,loop "$root/system.img" "$root/mount-system"
trap 'umount /data/h7-port-test-store/mount-system' EXIT
echo H7_SYSTEM_EROFS_MOUNT_OK
sha256sum "$root/mount-system/system/bin/init" "$root/mount-system/system/lib/ld-musl-aarch64.so.1"
echo H7_SYSTEM_EROFS_READ_OK
