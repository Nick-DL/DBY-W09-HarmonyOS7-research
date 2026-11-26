from pathlib import Path
p = Path(r"D:\MatePad11\HarmonyOS7-DBY-W09\work\run_samgr_permission_device.sh")
s = p.read_bytes().replace(b"\r\n", b"\n").decode()
orig = s
start = s.index('chroot "$root" /h7_samgr_identity > "$root/samgr-permission.log" 2>&1 &')
end = s.index('# Entry probes place brk at a hot stub entry.', start)
end2 = s.index('export LD_LIBRARY_PATH=', end)
old = s[start:end2]
new = '''# Entry probes place brk at a hot stub entry. The tracer must own SAMgr from
# exec, because the breakpoint can fire during SAMgr startup before any
# post-start attach could happen.
if [ "$phase" = samgr-entry-step ] || [ "$phase" = samgr-getentry-step ]; then
    if [ "$phase" = samgr-entry-step ]; then
        early_samgr_probe_log="$root/samgr-entry-probe.log"
        early_bp_original=d10203ff
    else
        early_samgr_probe_log="$root/samgr-getentry-probe.log"
        early_bp_original=d101c3ff
    fi
    : > "$early_samgr_probe_log"
    : > "$root/samgr-permission.log"
    H7_MULTITHREAD=1 H7_BP_ORIGINAL="$early_bp_original" \\
        timeout -k 2 120 chroot "$root" /composer_syscalls \\
        /h7_samgr_identity \\
        > "$early_samgr_probe_log" 2>&1 &
    samgr_trace_pid=$!
    samgr_pid=
    for attempt in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
        samgr_pid=$(ps -A -o PID,NAME | awk '$2=="samgr" && $1!=942 {print $1; exit}')
        [ -n "$samgr_pid" ] && break
        kill -0 "$samgr_trace_pid" 2>/dev/null || break
        sleep 0.5
    done
    [ -n "$samgr_pid" ]
    echo "SAMGR_PID=$samgr_pid"
    echo "EARLY_SAMGR_TRACE_PID=$samgr_trace_pid"
    samgr_ready=0
    for attempt in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25; do
        if grep -aq 'SAMGR: set samgr ready' /data/local/tmp/h7-samgr-diagnostic-kmsg; then
            samgr_ready=1
            break
        fi
        kill -0 "$samgr_pid" 2>/dev/null || break
        sleep 1
    done
    echo "SAMGR_READY=$samgr_ready"
    kill -0 "$samgr_pid"
else
    chroot "$root" /h7_samgr_identity > "$root/samgr-permission.log" 2>&1 &
    samgr_pid=$!
    sleep 3
    kill -0 "$samgr_pid"
    echo "SAMGR_PID=$samgr_pid"
fi

'''
s = s[:start] + new + s[end2:]
assert s != orig
p.write_bytes(s.encode())
print("patched", len(s))
