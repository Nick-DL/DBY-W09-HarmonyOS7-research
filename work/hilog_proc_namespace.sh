#!/system/bin/sh
set -eu
root=/data/local/tmp/h7-loader-test-20261107
# Caller is in new mount/network/PID namespaces and has made mount propagation private.
mkdir -p "$root/proc"
for node in urandom random null zero; do
 touch "$root/dev/$node"
 /data/local/tmp/h7-private-mount-exec -b "/dev/$node" "$root/dev/$node"
done
mount -t proc -o nosuid,nodev,noexec proc "$root/proc"
trap 'umount /data/local/tmp/h7-loader-test-20261107/proc' EXIT
chroot "$root" /system/bin/sh /hilog_roundtrip_test.sh
