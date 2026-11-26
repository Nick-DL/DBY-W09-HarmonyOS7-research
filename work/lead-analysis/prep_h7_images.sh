#!/system/bin/sh
# Prepare H7 data (f2fs) and metadata (ext4) loop images in /data staging.
set -u
S=/data/h7-port-test-store
cd "$S"
if [ ! -f data.img ]; then
  echo "creating sparse 8G data.img ..."
  dd if=/dev/zero of=data.img bs=1M count=0 seek=8192 2>/dev/null
  make_f2fs -f -l data data.img >/data/local/tmp/mkf2fs.log 2>&1 || echo "make_f2fs failed"
fi
ls -l data.img
if [ ! -f metadata.img ]; then
  echo "creating sparse 64M metadata.img ..."
  dd if=/dev/zero of=metadata.img bs=1M count=0 seek=64 2>/dev/null
  mke2fs -t ext4 -F metadata.img >/data/local/tmp/mke2fs.log 2>&1 || echo "mke2fs failed"
fi
ls -l metadata.img
sha256sum data.img metadata.img 2>/dev/null | head -2
echo "=== mkfs logs ==="
tail -5 /data/local/tmp/mkf2fs.log 2>/dev/null
tail -3 /data/local/tmp/mke2fs.log 2>/dev/null
df -h /data | tail -1
