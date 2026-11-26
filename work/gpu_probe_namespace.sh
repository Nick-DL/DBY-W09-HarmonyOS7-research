#!/system/bin/sh
set -eu
root=/data/local/tmp/h7-loader-test-20261107
# Private mount namespace was established by private_mount_exec.
mkdir -p "$root/proc" "$root/dev"
for node in kgsl-3d0 ion urandom random null zero; do
 if [ -e "/dev/$node" ]; then
  touch "$root/dev/$node"
  /data/local/tmp/h7-private-mount-exec -b "/dev/$node" "$root/dev/$node"
 fi
done
mount -t proc -o nosuid,nodev,noexec proc "$root/proc"
export LD_LIBRARY_PATH=/vendor/lib64/chipsetsdk:/lib64
chroot "$root" /dby_gpu_probe
rc=$?
echo GPU_PROBE_EXIT=$rc
exit "$rc"
