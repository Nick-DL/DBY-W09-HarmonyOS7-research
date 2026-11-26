#!/system/bin/sh
echo "=== h7-bringup listing (trace/root logs) ==="
ls -la /cache/h7-bringup/ | grep -E 'trace|root|render' 
echo "=== render-trace.log tail if exists ==="
if [ -f /cache/h7-bringup/render-trace.log ]; then
  wc -l /cache/h7-bringup/render-trace.log
  tail -60 /cache/h7-bringup/render-trace.log
else
  echo "render-trace.log MISSING"
fi
echo "=== root-render.log tail if exists ==="
if [ -f /cache/h7-bringup/root-render.log ]; then strings /cache/h7-bringup/root-render.log | head -20; fi
