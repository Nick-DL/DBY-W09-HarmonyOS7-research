#!/system/bin/sh
echo "start"
unshare -m -n -p -f /data/local/tmp/h7-private-mount-exec /system/bin/sh -c "echo inner-ok" 
echo "rc=$?"
unshare -m -n -p -f /data/local/tmp/h7-private-mount-exec /system/bin/sh -c "echo inner-ok2"
echo "rc2=$?"