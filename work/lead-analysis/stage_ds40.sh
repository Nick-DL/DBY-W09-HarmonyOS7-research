#!/system/bin/sh
for f in h7-snap-ds.txt hilog.bin hilog.txt h7-kmsg-ds.txt; do
  cp "/cache/h7-bringup/$f" "/data/local/tmp/40$f" 2>/dev/null
  chmod 644 "/data/local/tmp/40$f" 2>/dev/null
done
ls -l /data/local/tmp/40*
