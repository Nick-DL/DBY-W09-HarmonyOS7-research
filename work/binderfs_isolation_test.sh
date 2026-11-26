#!/system/bin/sh
set -eu
echo 'DISABLED: stock kernel panics on binderfs unmount; see binderfs-kernel-defect.md' >&2
exit 90
# Caller uses private_mount_exec after unshare -m to set MS_REC|MS_PRIVATE.
target=/data/local/tmp/h7-binderfs-isolation
mkdir -p "$target"
mount -t binder -o max=4 binder "$target"
trap 'umount /data/local/tmp/h7-binderfs-isolation' EXIT
echo HOST_BINDER
ls -l /dev/binderfs/binder
echo ISOLATED_BINDER
ls -l "$target"
echo BINDERFS_ISOLATION_MOUNT_OK
