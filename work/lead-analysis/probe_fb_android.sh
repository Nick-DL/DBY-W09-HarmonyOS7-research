#!/system/bin/sh
# Inspect framebuffer interfaces on DBY (same kernel in recovery).
echo "=== /dev/graphics ==="
ls -l /dev/graphics 2>&1
echo "=== /dev/fb* ==="
ls -l /dev/fb* 2>&1
echo "=== /sys/class/graphics ==="
ls -l /sys/class/graphics 2>&1
echo "=== fb0 attrs ==="
for f in name virtual_size stride bits_per_pixel modes blank; do
  echo -n "$f: "; cat /sys/class/graphics/fb0/$f 2>&1
done
echo "=== /dev/mapper? DRM ==="
ls -l /dev/dri 2>&1
ls /dev | grep -E 'fb|drm|graphics|kgsl' 2>&1
