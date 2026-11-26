#!/system/bin/sh
OUT=/data/local/tmp/h7cap
ROOT=/data/local/tmp/h7-composer-wrapper-20261114
mkdir -p "$OUT" 2>/dev/null || true
rm -f "$OUT"/* 2>/dev/null || true
echo "A:"; unshare -m -n -p -f /system/bin/true; echo "rcA=$?"
echo "B:"; unshare -m -n -p -f /data/local/tmp/h7-private-mount-exec /system/bin/sh -c "echo inner" ; echo "rcB=$?"
echo "C:"
unshare -m -n -p -f /data/local/tmp/h7-private-mount-exec /system/bin/sh -c "echo innerbg" > "$OUT/c.out" 2>&1 &
wait
echo "rcC=$?"; cat "$OUT/c.out"
echo "D:"
unshare -m -n -p -f /data/local/tmp/h7-private-mount-exec /system/bin/sh -c \
    "chroot $ROOT /hilog_sink /dev/unix/socket 200 & sink=\$!; /system/bin/sh /data/local/tmp/run_samgr_permission_device.sh animation; kill \$sink 2>/dev/null" \
    > "$OUT/d.out" 2>&1 &
sleep 3
head -3 "$OUT/d.out"
wait