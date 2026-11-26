#!/system/bin/sh
# Run within the project private mount, PID and network namespaces.
set -eu
t=/data/local/tmp/h7-param-full-test
h=/data/local/tmp/h7-private-mount-exec
img=/data/h7-port-test-store/system.img
base=$(mktemp -d "$t/init-entry.XXXXXX")
loop=
cleanup() {
    umount "$base/ram/root/proc" 2>/dev/null || true
    umount "$base/ram/root/.trace" 2>/dev/null || true
    umount "$base/ram/root/.init-copy" 2>/dev/null || true
    umount "$base/ram/root" 2>/dev/null || true
    umount "$base/ram" 2>/dev/null || true
    umount "$base/ro" 2>/dev/null || true
    if [ -n "$loop" ] && losetup "$loop" >/dev/null 2>&1; then losetup -d "$loop"; fi
    rmdir "$base/ro" "$base/ram" "$base"
}
trap cleanup EXIT
chmod 0755 "$t/wki_init_entry_copy" "$t/wki_init_entry_trace"
mkdir "$base/ro" "$base/ram"
loop=$(losetup -r -f -s "$img")
case "$loop" in /dev/block/loop[0-9]*|/dev/loop[0-9]*) ;; *) exit 3;; esac
mount -t erofs -o ro,nosuid,nodev "$loop" "$base/ro"
mount -t tmpfs -o size=8m,mode=0755 tmpfs "$base/ram"
mkdir "$base/ram/upper" "$base/ram/work" "$base/ram/root" "$base/ram/upper/dev"
touch "$base/ram/upper/.trace" "$base/ram/upper/.init-copy" "$base/ram/upper/dev/kmsg"
r=$base/ram/root
mount -t overlay -o "lowerdir=$base/ro,upperdir=$base/ram/upper,workdir=$base/ram/work" overlay "$r"
"$h" -b "$t/wki_init_entry_copy" "$r/.init-copy"
"$h" -b "$t/wki_init_entry_trace" "$r/.trace"
export LD_LIBRARY_PATH=/system/lib64:/system/lib64/platformsdk:/system/lib64/chipset-sdk-sp:/system/lib64/chipset-sdk
echo INIT_ENTRY_ROOT=overlay
mount -t proc -o ro,nosuid,nodev,noexec proc "$r/proc"
timeout -k 1 8 chroot "$r" /.trace /.init-copy --second-stage 0
