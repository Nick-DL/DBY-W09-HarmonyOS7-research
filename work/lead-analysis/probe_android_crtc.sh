#!/system/bin/sh
D=/sys/kernel/debug/dri/0
echo "=== Android active crtc134 status (for comparison with our initrd config) ==="
cat "$D/crtc134/status" 2>/dev/null
echo
echo "=== Android crtc134 fence_status ==="
cat "$D/crtc134/fence_status" 2>/dev/null
echo
echo "=== Android crtc134 state ==="
cat "$D/crtc134/state" 2>/dev/null
echo
echo "=== plane list (active plane ids) ==="
ls "$D" | grep -E '^plane' | head -20
echo "=== DSI-1 esd_status_interval ==="
cat "$D/DSI-1/esd_status_interval" 2>/dev/null
