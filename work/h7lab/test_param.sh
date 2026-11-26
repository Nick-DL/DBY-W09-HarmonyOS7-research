#!/system/bin/sh
H=/data/local/tmp/h7lab
echo "=== param get (should reach init param service) ==="
timeout 8 $H exec /system/bin/param get bootevent.boot_completed 2>&1 | head -8
echo "=== param set test value ==="
timeout 8 $H exec /system/bin/param set h7lab.test 1 2>&1 | head -8
echo "=== param get test ==="
timeout 8 $H exec /system/bin/param get h7lab.test 2>&1 | head -8
echo "=== param ls sample ==="
timeout 8 $H exec /system/bin/param ls 2>&1 | head -15
echo "=== DONE ==="
