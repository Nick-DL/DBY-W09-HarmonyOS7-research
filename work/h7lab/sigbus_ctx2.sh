#!/system/bin/sh
F=/data/local/tmp/tr2.log
T=/data/local/tmp/tr2.txt
if [ ! -f "$T" ]; then strings "$F" > "$T"; fi
N=$(grep -n 'signal 7' "$T" | head -1 | cut -d: -f1)
echo "FIRST_SIGBUS_LINE=$N (text lines: $(wc -l < "$T"))"
ST=$((N-90))
[ "$ST" -lt 1 ] && ST=1
sed -n "${ST},$((N+2))p" "$T"
