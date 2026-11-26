#!/system/bin/sh
echo "T5: -m -f helper sh donor_extract"
unshare -m -f /data/local/tmp/h7-private-mount-exec /system/bin/sh /data/local/tmp/donor_extract.sh 2>&1 | head -20 || echo "T5_FAIL"
echo "T6: -m -n -p -f helper sh donor_extract"
unshare -m -n -p -f /data/local/tmp/h7-private-mount-exec /system/bin/sh /data/local/tmp/donor_extract.sh 2>&1 | head -20 || echo "T6_FAIL"
echo "T7: -m -f helper sh -c echo"
unshare -m -f /data/local/tmp/h7-private-mount-exec /system/bin/sh -c "echo inner-ok" 2>&1 || echo "T7_FAIL"