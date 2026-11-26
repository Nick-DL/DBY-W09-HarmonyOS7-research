#!/system/bin/sh
# Run inside private mount, network and PID namespaces.
set -eu
stage=/data/local/tmp/h7-param-full-test
system_image=/data/h7-port-test-store/system.img
base=$(mktemp -d "$stage/wki-path.XXXXXX")
loop=
erofs=
ram=
merged=
probe_mount=
token_mount=
cleanup() {
    if [ -n "$token_mount" ]; then umount "$token_mount" || return; fi
    if [ -n "$probe_mount" ]; then umount "$probe_mount" || return; fi
    if [ -n "$merged" ]; then umount "$merged" || return; fi
    if [ -n "$ram" ]; then umount "$ram" || return; fi
    if [ -n "$erofs" ]; then umount "$erofs" || return; fi
    if [ -n "$loop" ] && losetup "$loop" >/dev/null 2>&1; then losetup -d "$loop" || return; fi
    rmdir "$base/ram" "$base/raw" "$base"
}
trap cleanup EXIT
chmod 0755 "$stage/wki_root_path_probe"
mkdir "$base/raw" "$base/ram"
loop=$(losetup -r -f -s "$system_image")
case "$loop" in
    /dev/block/loop[0-9]*|/dev/loop[0-9]*) ;;
    *) echo "Unexpected loop device: $loop"; exit 3;;
esac
mount -t erofs -o ro,nosuid,nodev "$loop" "$base/raw"
erofs=$base/raw
mount -t tmpfs -o size=8m,mode=0755 tmpfs "$base/ram"
ram=$base/ram
mkdir "$ram/upper" "$ram/work" "$ram/root"
touch "$ram/upper/.wki-path-probe"
mkdir "$ram/upper/dev"
touch "$ram/upper/dev/access_token_id"
mount -t overlay -o "lowerdir=$erofs,upperdir=$ram/upper,workdir=$ram/work" overlay "$ram/root"
merged=$ram/root

echo "ROOT_VIEW overlay"
probe_path=$merged/.wki-path-probe
/data/local/tmp/h7-private-mount-exec -b "$stage/wki_root_path_probe" "$probe_path"
probe_mount=$probe_path
LD_LIBRARY_PATH=/system/lib64:/system/lib64/platformsdk:/system/lib64/chipset-sdk-sp \
    unshare -p -f chroot "$merged" /.wki-path-probe

echo "ROOT_VIEW overlay with access-token device"
node="$merged/dev/access_token_id"
/data/local/tmp/h7-private-mount-exec -b /dev/access_token_id "$node"
token_mount=$node
[ -c "$node" ]
LD_LIBRARY_PATH=/system/lib64:/system/lib64/platformsdk:/system/lib64/chipset-sdk-sp \
    unshare -p -f chroot "$merged" /.wki-path-probe
