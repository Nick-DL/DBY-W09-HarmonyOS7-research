#!/system/bin/sh
H=/data/local/tmp/h7lab
echo "=== param files in lab ==="
$H exec /system/bin/sh -c 'ls -l /dev/__parameters__' 2>/dev/null | head -15
echo "=== trace samgr (5s) ==="
timeout 6 $H trace /system/bin/samgr 2>/dev/null > /data/local/tmp/tr3.log
strings /data/local/tmp/tr3.log > /data/local/tmp/tr3.txt
echo "lines=$(wc -l < /data/local/tmp/tr3.txt)"
N=$(grep -n 'signal' /data/local/tmp/tr3.txt | head -1 | cut -d: -f1)
echo "FIRST_SIG_LINE=$N"
if [ -n "$N" ]; then
  ST=$((N-40)); [ "$ST" -lt 1 ] && ST=1
  sed -n "${ST},$((N+4))p" /data/local/tmp/tr3.txt
else
  tail -40 /data/local/tmp/tr3.txt
fi
