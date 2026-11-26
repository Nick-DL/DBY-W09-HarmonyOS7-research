from pathlib import Path
p = Path(r"D:\MatePad11\HarmonyOS7-DBY-W09\work\run_samgr_permission_device.sh")
s = p.read_bytes().replace(b"\r\n", b"\n").decode()
old = '''    samgr_trace_pid=$!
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
'''
new = '''    samgr_trace_pid=$!
    samgr_pid=
    samgr_host_pid=
    for attempt in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
        samgr_host_pid=$(ps -A -o PID,NAME | awk '$2=="samgr" && $1!=942 {print $1; exit}')
        [ -n "$samgr_host_pid" ] && break
        kill -0 "$samgr_trace_pid" 2>/dev/null || break
        sleep 0.5
    done
    [ -n "$samgr_host_pid" ]
    echo "SAMGR_HOST_PID=$samgr_host_pid"
    echo "EARLY_SAMGR_TRACE_PID=$samgr_trace_pid"
    samgr_ready=0
    for attempt in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25; do
        if grep -aq 'SAMGR: set samgr ready' /data/local/tmp/h7-samgr-diagnostic-kmsg; then
            samgr_ready=1
            break
        fi
        [ -d "/proc/$samgr_host_pid" ] || break
        kill -0 "$samgr_trace_pid" 2>/dev/null || break
        sleep 1
    done
    echo "SAMGR_READY=$samgr_ready"
    [ -d "/proc/$samgr_host_pid" ]
    kill -0 "$samgr_trace_pid"
'''
assert s.count(old) == 1, s.count(old)
s = s.replace(old, new)
p.write_bytes(s.encode())
print("patched", len(s))
