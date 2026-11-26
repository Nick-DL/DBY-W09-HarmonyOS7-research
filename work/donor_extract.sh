#!/system/bin/sh
# Read-only inspection of the donor system image inside a private mount
# namespace. Copies the graphic boot assets out to /data/local/tmp and unmounts
# again; no partition is written.
set -eu
IMG=/data/h7-port-test-store/system.img
MNT=/data/local/tmp/h7mnt
OUT=/data/local/tmp

mkdir -p "$MNT"
mount -t erofs -o ro,loop "$IMG" "$MNT"
echo "MOUNT_OK"
ls "$MNT" | head -20
for f in "$MNT/etc/graphic/bootpic.zip" "$MNT/etc/graphic/bootvideo.mp4" \
         "$MNT/etc/bootanimation/bootanimation_custom_config.json"; do
    if [ -f "$f" ]; then
        base=$(basename "$f")
        cp "$f" "$OUT/donor-$base"
        echo "COPIED $f -> $OUT/donor-$base"
        ls -l "$OUT/donor-$base"
    else
        echo "MISSING $f"
    fi
done
ls "$MNT/etc/graphic/" 2>&1 | head -20
umount "$MNT"
echo "UMOUNT_OK"