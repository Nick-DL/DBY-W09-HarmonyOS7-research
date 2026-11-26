#!/system/bin/sh
# Feasibility probe 2: mount donor erofs, build overlay, private binderfs, chroot, run H7 sh.
set -x
LAB=/data/h7-lab
SYSIMG=/data/h7-port-test-store/system.img
rm -rf $LAB
mkdir -p $LAB/lower $LAB/upper $LAB/usr $LAB/work $LAB/dev $LAB/proc $LAB/sys $LAB/data
# free loop device
LOOP=$(losetup -f 2>/dev/null)
echo "loop=$LOOP"
losetup $LOOP $SYSIMG 2>&1
mount -t erofs -o ro $LOOP $LAB/lower 2>&1
ls $LAB/lower | head -5
# overlay: lower=erofs, upper=tmpfs dir, work=tmpfs dir
mount -t overlay overlay -o lowerdir=$LAB/lower,upperdir=$LAB/upper,workdir=$LAB/work $LAB/usr 2>&1
ls $LAB/usr | head -5
# private binderfs instance
mkdir -p $LAB/binderfs
mount -t binder binder $LAB/binderfs 2>&1
ls -l $LAB/binderfs | head -5
# build chroot /dev from Android's device nodes (bind) and private binder
bind_mount() { mount --bind "$1" "$2" 2>&1; }
mkdir -p $LAB/usr/dev $LAB/usr/proc $LAB/usr/sys $LAB/usr/data
bind_mount /dev $LAB/usr/dev
bind_mount /proc $LAB/usr/proc
bind_mount /sys $LAB/usr/sys
bind_mount /data $LAB/usr/data
# private binderfs node inside /dev
mount --bind $LAB/binderfs/binder $LAB/usr/dev/binder 2>&1
# run H7 shell in chroot
chroot $LAB/usr /system/bin/sh -c 'id; echo H7SH-OK; ls / | head' 2>&1
echo "--- run H7 samgr briefly ---"
chroot $LAB/usr /system/bin/samgr > $LAB/samgr.out 2>&1 &
SPID=$!
sleep 4
ps -A 2>/dev/null | grep samgr | head -3
cat $LAB/samgr.out | head -20
kill $SPID 2>/dev/null
sleep 1
echo "--- cleanup ---"
umount $LAB/usr/dev/binder 2>&1
umount $LAB/usr/dev $LAB/usr/proc $LAB/usr/sys $LAB/usr/data 2>&1
umount $LAB/binderfs 2>&1
umount $LAB/usr 2>&1
umount $LAB/lower 2>&1
losetup -d $LOOP 2>&1
echo PROBE2-DONE
