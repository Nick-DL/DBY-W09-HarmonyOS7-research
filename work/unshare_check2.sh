#!/system/bin/sh
unshare -m -n -p -f /system/bin/true
echo "script_rc=$?"
unshare -m -n -p -f /data/local/tmp/h7-private-mount-exec /system/bin/sh -c "echo inner_ok"
echo "helper_rc=$?"