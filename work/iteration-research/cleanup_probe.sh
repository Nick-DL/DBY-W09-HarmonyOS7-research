#!/system/bin/sh
# Cleanup leftover mounts from probe4 (mount propagation leak). No process kills.
echo "=== losetup before ==="
losetup -a 2>&1
for m in /data/h7-lab/usr/data /data/h7-lab/usr/sys /data/h7-lab/usr/proc /data/h7-lab/binderfs /data/h7-lab/usr/dev /data/h7-lab/usr /data/h7-lab/lower; do
  umount "$m" 2>&1 && echo "umounted $m"
done
echo "=== loop detach ==="
for L in $(losetup -a 2>/dev/null | awk -F: '{print $1}'); do
  case "$L" in
    *loop29*) losetup -d "$L" 2>&1 && echo "detached $L";;
  esac
done
rm -rf /data/h7-lab
echo "=== mounts left ==="
mount 2>/dev/null | grep h7-lab | head
losetup -a 2>&1 | head
echo "=== samgr processes (should be Android's only) ==="
ps -A 2>/dev/null | grep -E 'samgr' | head -5
echo CLEANUP-DONE
