#!/system/bin/sh
# baseline: Android task count + how many user processes exist
cat /proc/loadavg
echo "--- userspace procs (non-kernel, comm not in brackets):"
n=0; k=0
for p in /proc/[0-9]*; do
  [ -r "$p/stat" ] || continue
  n=$((n+1))
done
echo "proc dirs: $n"
echo "--- sample comms:"
for p in $(ls /proc | grep -E '^[0-9]+$' | head -40); do
  [ -r "/proc/$p/comm" ] && echo -n "$p:$(cat /proc/$p/comm 2>/dev/null) "
done
echo
