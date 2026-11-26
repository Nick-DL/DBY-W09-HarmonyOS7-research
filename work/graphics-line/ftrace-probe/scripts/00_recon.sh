#!/bin/bash
# task-24 recon: DBY tracing capabilities + H7 libc uprobe offsets + preinit v88 insertion points.
set -u
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
OUT=$P/work/graphics-line/ftrace-probe
EV=$OUT/evidence
mkdir -p "$EV" "$OUT/scripts" "$OUT/analysis"
K=$P/work/current-kallsyms.txt
CFG=$P/outputs/baseline-20261107/kernel.config
SYS=/var/tmp/w10sys/system
VEN=/var/tmp/w10mnt-vendor
PRE=$P/work/boot-image/h7/h7_preinit_v88.c
{
echo '=== 1) DBY 4.19 tracing config (full grep) ==='
grep -E 'CONFIG_(FTRACE|FUNCTION_TRACER|FUNCTION_GRAPH|DYNAMIC_FTRACE|FTRACE_SYSCALLS|TRACEPOINTS|EVENT_TRACING|TRACEFS|KPROBES|KPROBE_EVENTS|UPROBES|UPROBE_EVENTS|BPF_EVENTS|PLUGIN_USER_EVENT|HAVE_SYSCALL_TRACEPOINTS|DEBUG_FS|STACKTRACE|STACK_TRACER|IRQSOFF_TRACER|PREEMPTIRQ|SCHED_TRACER|HWLAT_TRACER|MMIOTRACE|PSTORE|RAMOOPS|IKCONFIG)' "$CFG" | sort
echo
echo '=== 2) tracing kernel symbols present in running device (current-kallsyms) ==='
for p in 'ftrace_' 'tracefs_' 'trace_event' 'register_kprobe' 'kprobe_events' 'uprobe_' '__arm64_sys_ioctl' '__arm64_sys_openat' '__arm64_sys_open' '__arm64_sys_mmap' '__arm64_sys_write' 'tracing_' 'panic_print' 'ftrace_dump_on_oops'; do
  n=$(grep -cE " $p" "$K" 2>/dev/null || true)
  echo "--- $p -> $n"; grep -E " $p" "$K" 2>/dev/null | awk '{print $3}' | head -6 | tr '\n' ' '; echo
done
echo
echo '=== 3) H7 libc / EGL / maleoon dynsym offsets for uprobe candidates ==='
for lib in "$SYS/lib64/libc.so" "$SYS/lib64/libEGL.so" "$VEN/lib64/passthrough/libmaleoon_v300.so" "$SYS/lib64/libGLESv3.so"; do
  [ -f "$lib" ] || { echo "MISSING $lib"; continue; }
  echo "--- $lib ($(stat -c%s "$lib") B)"
  readelf --dyn-syms -W "$lib" 2>/dev/null | awk '$4=="FUNC"{print $2, $8}' | grep -wE 'ioctl|open|openat|mmap|write|syscall|eglInitialize|eglCreateContext|vk_icdNegotiateLoaderICDInterfaceVersion|LoadVendorDriver' | head -12
done
echo
echo '=== 4) preinit v88: helpers / mount cache / fork-exec service / switch_root / markers ==='
grep -nE 'static (i64|int|void) (sys1|sys3|sys4|sys6|mlog|open_wr|open_rd|copy_file|mount_retry|mknod_hardcoded)|/mnt/cache|h7-bringup|switch_root|execve|fork|SYS_execve|SYS_fork|R87-EXEC-RENDER|RENDER|svc_paths|start_one|deadman|dmesg|kmsg' "$PRE" 2>/dev/null | head -80
echo
echo '=== 5) preinit v88 tail: main flow order (last 120 lines) ==='
tail -120 "$PRE"
} > "$EV/00-recon.txt" 2>&1
echo "wrote $EV/00-recon.txt"
wc -l "$EV/00-recon.txt"
