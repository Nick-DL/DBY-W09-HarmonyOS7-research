#!/system/bin/sh
cp /cache/h7-bringup/preinit-status.txt /data/local/tmp/s57.txt 2>/dev/null
cp /cache/h7-bringup/h7-kmsg-ds.txt /data/local/tmp/k57.txt 2>/dev/null
chmod 644 /data/local/tmp/s57.txt /data/local/tmp/k57.txt 2>/dev/null
echo "=== status ==="
cat /data/local/tmp/s57.txt 2>/dev/null
echo "=== SAMGR lines ==="
grep -a SAMGR /data/local/tmp/k57.txt 2>/dev/null | head -10
echo "=== binder lines ==="
grep -a -i binder /data/local/tmp/k57.txt 2>/dev/null | head -10
ls -l /data/local/tmp/s57.txt
