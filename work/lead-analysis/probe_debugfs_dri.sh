#!/system/bin/sh
echo "=== sde module params ==="
ls /sys/module/sde*/parameters 2>/dev/null | head -40
for m in /sys/module/sde*/parameters/*; do echo -n "$m = "; cat "$m" 2>/dev/null | head -1; done 2>/dev/null | head -20
echo "=== drm module params ==="
ls /sys/module/drm/parameters 2>/dev/null
for m in /sys/module/drm/parameters/*; do echo -n "$m = "; cat "$m" 2>/dev/null | head -1; done 2>/dev/null
echo "=== debugfs dri ==="
ls -l /sys/kernel/debug/dri 2>/dev/null | head
ls /sys/kernel/debug/dri/0 2>/dev/null | head -40
ls /sys/kernel/debug/dri/0/*/ 2>/dev/null | head -40
echo "=== sde related debugfs roots ==="
ls /sys/kernel/debug 2>/dev/null | grep -iE 'sde|mdss|disp|drm' | head -20
echo "=== display timing in debugfs ==="
for f in /sys/kernel/debug/dri/0/sde_crtc* /sys/kernel/debug/dri/0/crtc* /sys/kernel/debug/dri/0/state; do
  [ -e "$f" ] && echo "$f exists"
done
