#!/system/bin/sh
B=/data/log/bbox
echo "=== newest bbox entries ==="
ls -lt "$B" 2>/dev/null | head -15
echo "=== files modified in last 60 min ==="
find "$B" -type f -mmin -60 2>/dev/null | head -20
echo "=== look for panic traces in recent entries ==="
for d in $(ls -lt "$B" 2>/dev/null | awk 'NR>1 && NR<=6 {print $NF}'); do
  echo "---- $d"
  ls -la "$B/$d" 2>/dev/null | head -8
done
echo "=== DONE ==="
