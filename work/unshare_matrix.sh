#!/system/bin/sh
ROOT=/data/local/tmp/h7-composer-wrapper-20261114
echo "pf:"; unshare -m -n -p -f /system/bin/true; echo "pf_rc=$?"
echo "fg:"
unshare -m -n -p -f /data/local/tmp/h7-private-mount-exec /system/bin/sh -c "echo INNER_OK" 2>&1
echo "fg_rc=$?"
echo "bg:"
unshare -m -n -p -f /data/local/tmp/h7-private-mount-exec /system/bin/sh -c "echo INNER_BG_OK" > /data/local/tmp/h7cap/bg.out 2>&1 &
bgpid=$!
wait $bgpid
echo "bg_rc=$?"
cat /data/local/tmp/h7cap/bg.out 2>/dev/null
rm -f /data/local/tmp/h7cap/bg.out