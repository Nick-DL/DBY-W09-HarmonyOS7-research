#!/system/bin/sh
H=/data/local/tmp/h7lab
$H killall 2>/dev/null
echo "=== trace samgr 20s ==="
timeout 20 $H trace /system/bin/samgr > /data/local/tmp/tr6.log 2>/dev/null
echo "RC=$?"
strings /data/local/tmp/tr6.log > /data/local/tmp/tr6.txt
echo "lines=$(wc -l < /data/local/tmp/tr6.txt)"
echo "--- signal / done lines ---"
grep -aE 'signal|trace: done|child status|maps:' /data/local/tmp/tr6.txt | head -8
echo "--- last 12 ---"
tail -12 /data/local/tmp/tr6.txt
echo "=== DONE ==="
