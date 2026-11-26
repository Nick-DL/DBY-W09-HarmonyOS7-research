#!/system/bin/sh
# Safe feasibility probe 4: everything inside a private mount namespace; no broad pkill.
set -x
echo "=== unshare help ==="
unshare --help 2>&1 | head -25
echo "=== timeout tool ==="
which timeout 2>&1
echo "=== mknod test on /data ==="
mknod /data/h7-mknod-test c 1 3 2>&1 && echo MKNOD-OK && rm -f /data/h7-mknod-test
echo "=== run lab inside private mount namespace ==="
unshare -m -- sh -c '
set -x
LAB=/data/h7-lab
SYSIMG=/data/h7-port-test-store/system.img
rm -rf $LAB
mkdir -p $LAB/lower $LAB/upper $LAB/usr $LAB/work
LOOP=$(losetup -f)
echo "loop=$LOOP"
losetup $LOOP $SYSIMG
mount -t erofs -o ro $LOOP $LAB/lower
mount -t overlay overlay -o lowerdir=$LAB/lower,upperdir=$LAB/upper,workdir=$LAB/work $LAB/usr
mkdir -p $LAB/usr/dev $LAB/usr/proc $LAB/usr/sys $LAB/usr/data
mount -t tmpfs tmpfs $LAB/usr/dev
# device nodes needed by H7 services (major,minor)
mknod $LAB/usr/dev/null c 1 3
mknod $LAB/usr/dev/zero c 1 5
mknod $LAB/usr/dev/random c 1 8
mknod $LAB/usr/dev/urandom c 1 9
mknod $LAB/usr/dev/console c 5 1
mknod $LAB/usr/dev/tty c 5 0
mknod $LAB/usr/dev/ptmx c 5 2
mknod $LAB/usr/dev/dri/card0 c 226 0 2>/dev/null
mkdir -p $LAB/usr/dev/dri
mknod $LAB/usr/dev/dri/card0 c 226 0
# private binderfs + binder node
mkdir -p $LAB/binderfs
mount -t binder binder $LAB/binderfs
BMINOR=$(stat -c %t:%T $LAB/binderfs/binder 2>/dev/null)
echo "binder node major:minor(hex)=$BMINOR"
ls -l $LAB/binderfs/binder
mknod $LAB/usr/dev/binder c 484 5 2>/dev/null || mknod $LAB/usr/dev/binder c 484 5
ls -l $LAB/usr/dev
mount -o bind /proc $LAB/usr/proc
mount -o bind /sys $LAB/usr/sys
mount -o bind /data $LAB/usr/data
echo "=== chroot H7 sh ==="
chroot $LAB/usr /system/bin/sh -c "id; ls /dev; echo H7SH-OK" 2>&1 | tail -20
echo "=== chroot H7 samgr (background, 6s) ==="
chroot $LAB/usr /system/bin/samgr > /data/h7-lab/samgr.out 2>&1 &
SPID=$!
sleep 6
ps -A | grep -E "samgr" | head -5
kill $SPID 2>/dev/null
sleep 1
tail -30 /data/h7-lab/samgr.out | strings | head -30
echo LAB-DONE
' 2>&1
echo PROBE4-DONE
