#!/system/bin/sh
echo "T1"; unshare -m /system/bin/echo m-only-ok 2>&1 || echo "T1_FAIL"
echo "T2"; unshare -m -f /system/bin/echo m-fork-ok 2>&1 || echo "T2_FAIL"
echo "T3"; unshare -m -n -p -f /system/bin/echo mnpg-ok 2>&1 || echo "T3_FAIL"
echo "T4"; unshare -m -n -p -f /data/local/tmp/h7-private-mount-exec /system/bin/echo helper-ok 2>&1 || echo "T4_FAIL"