#!/system/bin/sh
F=/data/local/tmp/tr2.log
N=$(grep -n 'signal 7' "$F" | head -1 | cut -d: -f1)
echo "FIRST_SIGBUS_LINE=$N"
ST=$((N-90))
[ "$ST" -lt 1 ] && ST=1
sed -n "${ST},$((N+2))p" "$F"
echo "=== last 10 before ==="
sed -n "$((N-10)),$((N-1))p" "$F"
