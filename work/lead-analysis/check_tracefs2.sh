#!/system/bin/sh
T=/sys/kernel/debug/tracing
for d in drm binder dma_fence kgsl msm_drm sde; do
  echo "== $d =="
  ls "$T/events/$d" 2>/dev/null | head -20
done
echo "== enable file sample =="
cat "$T/events/enable" 2>/dev/null | head -2
echo "== trace sample size =="
ls -l "$T/trace" 2>/dev/null
echo "== set_event_pid =="
cat "$T/set_event_pid" 2>/dev/null | head -2
echo "== options =="
ls "$T/options" 2>/dev/null | head -10
