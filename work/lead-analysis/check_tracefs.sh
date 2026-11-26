#!/system/bin/sh
T=/sys/kernel/debug/tracing
echo "EVENTS_COUNT:"
ls "$T/available_events" 2>/dev/null | wc -l
echo "SYSCALL_EVENTS:"
ls "$T/available_events" 2>/dev/null | grep -iE 'sys_enter|sys_exit|openat|ioctl|panic|do_exit' | head -10
echo "TRACERS:"
cat "$T/available_tracers" 2>/dev/null
echo "KPROBE_FILES:"
ls "$T" 2>/dev/null | grep -i kprobe
echo "EVENT_DIRS:"
ls "$T/events" 2>/dev/null | head -25
echo "KPROBE_EVENTS_HEAD:"
head -3 "$T/kprobe_events" 2>/dev/null
echo "DYNAMIC_EVENTS:"
head -3 "$T/dynamic_events" 2>/dev/null
