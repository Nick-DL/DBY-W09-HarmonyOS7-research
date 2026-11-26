#!/system/bin/sh
# Read reboot-record related partitions for the reason written by H7 init.
set -u
for p in rrecord bootfail_info log; do
  echo "=== $p ==="
  dd if=/dev/block/by-name/$p of=/data/local/tmp/$p.img bs=1M 2>/dev/null
  ls -l /data/local/tmp/$p.img
  sha256sum /data/local/tmp/$p.img
done
echo "=== strings in rrecord (last lines) ==="
strings -a /data/local/tmp/rrecord.img | tail -40
