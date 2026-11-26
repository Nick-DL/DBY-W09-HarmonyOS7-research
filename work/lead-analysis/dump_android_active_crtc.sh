#!/system/bin/sh
# wake screen and dump active crtc/plane config on Android for comparison
input keyevent KEYCODE_WAKEUP 2>/dev/null
sleep 2
D=/sys/kernel/debug/dri/0
for c in $(ls "$D" | grep -E '^crtc[0-9]+$'); do
  st=$(cat "$D/$c/status" 2>/dev/null | head -1)
  case "$st" in
    *height:*) echo "=== $c: $(echo "$st" | tr '\n' ' ')"; cat "$D/$c/status" 2>/dev/null | head -40;;
  esac
done
echo
echo "=== all crtc? ==="
ls "$D" | grep -E '^crtc' | head -20
echo "=== DSI-1 fb_kmap / force ==="
cat "$D/DSI-1/force" 2>/dev/null | head -3
