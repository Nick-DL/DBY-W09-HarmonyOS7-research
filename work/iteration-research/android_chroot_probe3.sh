#!/system/bin/sh
# Feasibility probe 3: H7 samgr inside Android chroot with private binderfs + fresh /dev.
set -x
LAB=/data/h7-lab
SYSIMG=/data/h7-port-test-store/system.img
umount /data/h7-lab/usr/dev 2>/dev/null
umount /data/h7-lab/usr/proc 2>/dev/null
umount /data/h7-lab/usr/sys 2>/dev/null
umount /data/h7-lab/usr/data 2>/dev/null
umount /data/h7-lab/usr 2>/dev/null
umount /data/h7-lab/lower 2>/dev/null
umount /data/h7-lab/binderfs 2>/dev/null
rm -rf $LAB
mkdir -p $LAB/lower $LAB/upper $LAB/usr $LAB/work
LOOP=$(losetup -f 2>/dev/null)
losetup $LOOP $SYSIMG
mount -t erofs -o ro $LOOP $LAB/lower
mount -t overlay overlay -o lowerdir=$LAB/lower,upperdir=$LAB/upper,workdir=$LAB/work $LAB/usr
# private binderfs
mkdir -p $LAB/binderfs
mount -t binder binder $LAB/binderfs
echo "=== private binderfs ==="
ls -l $LAB/binderfs
# fresh chroot /dev tree (avoid touching Android's /dev/binder)
mkdir -p $LAB/usr/dev/dri $LAB/usr/dev/unix/socket $LAB/usr/dev/binderfs $LAB/usr/proc $LAB/usr/sys $LAB/usr/data
mkfile_bind() {
  # $1 = source device node, $2 = target inside chroot
  touch "$2" 2>/dev/null
  mount -o bind "$1" "$2" 2>&1
}
mkfile_bind /dev/null   $LAB/usr/dev/null
mkfile_bind /dev/zero   $LAB/usr/dev/zero
mkfile_bind /dev/random $LAB/usr/dev/random
mkfile_bind /dev/urandom $LAB/usr/dev/urandom
mkfile_bind /dev/ptmx   $LAB/usr/dev/ptmx
mkfile_bind /dev/tty    $LAB/usr/dev/tty
mkfile_bind /dev/console $LAB/usr/dev/console 2>&1
mkfile_bind /dev/dri/card0 $LAB/usr/dev/dri/card0 2>&1
# private binder node (binderfs node) bound to /dev/binder
touch $LAB/usr/dev/binder
mount -o bind $LAB/binderfs/binder $LAB/usr/dev/binder 2>&1
ls -l $LAB/usr/dev | head -15
# bind proc/sys/data
mount -o bind /proc $LAB/usr/proc 2>&1
mount -o bind /sys $LAB/usr/sys 2>&1
mount -o bind /data $LAB/usr/data 2>&1
echo "=== chroot sanity ==="
chroot $LAB/usr /system/bin/sh -c 'id; ls /dev | head; echo CHROOT-OK' 2>&1 | tail -20
echo "=== run samgr under chroot (private binder) ==="
chroot $LAB/usr /system/bin/samgr > $LAB/samgr.out 2>&1 &
SPID=$!
sleep 5
ps -A 2>/dev/null | grep -E 'samgr' | head -5
echo "--- samgr.out head ---"
head -30 $LAB/samgr.out
kill $SPID 2>/dev/null
sleep 1
pkill -f '/system/bin/samgr' 2>/dev/null
echo "=== cleanup ==="
umount $LAB/usr/proc 2>/dev/null; umount $LAB/usr/sys 2>/dev/null; umount $LAB/usr/data 2>/dev/null
for f in null zero random urandom ptmx tty console dri/card0 binder; do umount $LAB/usr/dev/$f 2>/dev/null; done
umount $LAB/usr 2>/dev/null
umount $LAB/binderfs 2>/dev/null
umount $LAB/lower 2>/dev/null
losetup -d $LOOP 2>/dev/null
echo PROBE3-DONE
