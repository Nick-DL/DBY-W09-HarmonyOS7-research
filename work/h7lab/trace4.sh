#!/system/bin/sh
H=/data/local/tmp/h7lab
echo "=== STATUS ==="
$H status
echo "=== TRACE RUN ==="
timeout 8 $H trace /system/bin/samgr > /data/local/tmp/tr4.log 2>/data/local/tmp/tr4.err
echo "RC=$?"
echo "tr4.log bytes: $(wc -c < /data/local/tmp/tr4.log)"
echo "tr4.err head:"
head -5 /data/local/tmp/tr4.err
echo "tr4.log head:"
strings /data/local/tmp/tr4.log | head -10
echo "=== DONE ==="
