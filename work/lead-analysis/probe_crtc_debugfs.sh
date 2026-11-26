#!/system/bin/sh
D=/sys/kernel/debug/dri/0
echo "=== crtc134 dir ==="
ls -l "$D/crtc134" 2>/dev/null | head -20
for f in "$D/crtc134"/*; do
  [ -f "$f" ] || continue
  echo "--- $(basename $f) (size $(wc -c < $f 2>/dev/null))"
  head -c 800 "$f" 2>/dev/null; echo
done
echo
echo "=== DSI-1 dir ==="
ls -l "$D/DSI-1" 2>/dev/null | head
echo "=== framebuffer dir ==="
ls -l "$D/framebuffer" 2>/dev/null | head -10
echo "=== name ==="
cat "$D/name" 2>/dev/null
