from pathlib import Path
p = Path('work/run_samgr_permission_device.sh')
s = p.read_text()
old1 = '''echo "SAMGR_PID=$samgr_pid"

export LD_LIBRARY_PATH=/lib64:/vendor/lib64
'''
new1 = '''echo "SAMGR_PID=$samgr_pid"

# Entry probes place brk at a hot stub entry. Attach the tracer before RenderService
# starts, otherwise its first registration transaction hits an untraced brk and SAMgr dies.
if [ "$phase" = samgr-entry-step ] || [ "$phase" = samgr-getentry-step ]; then
    if [ "$phase" = samgr-entry-step ]; then
        early_samgr_probe_log="$root/samgr-entry-probe.log"
    else
        early_samgr_probe_log="$root/samgr-getentry-probe.log"
    fi
    : > "$early_samgr_probe_log"
    H7_MULTITHREAD=1 H7_ATTACH_PID="$samgr_pid" H7_BP_ORIGINAL=7f2303d5 \\
        timeout -k 2 90 chroot "$root" /composer_syscalls \\
        /h7_samgr_identity \\
        > "$early_samgr_probe_log" 2>&1 &
    samgr_trace_pid=$!
    sleep 3
    kill -0 "$samgr_trace_pid"
    echo "EARLY_SAMGR_TRACE_PID=$samgr_trace_pid"
fi

export LD_LIBRARY_PATH=/lib64:/vendor/lib64
'''
assert s.count(old1) == 1, s.count(old1)
s = s.replace(old1, new1)
old2 = '''        if [ "$phase" = samgr-query-step ] || [ "$phase" = samgr-get-step ] || [ "$phase" = samgr-entry-step ] || [ "$phase" = samgr-getentry-step ]; then
            "$helper" -b "$root/lib64/samgr-proxy-generic-probe.so" \\
                "$root/lib64/libsamgr_proxy.z.so"
            if [ "$phase" = samgr-entry-step ]; then
                samgr_bp_original=7f2303d5
                samgr_probe_log="$root/samgr-entry-probe.log"
            elif [ "$phase" = samgr-getentry-step ]; then
                samgr_bp_original=7f2303d5
                samgr_probe_log="$root/samgr-getentry-probe.log"
            elif [ "$phase" = samgr-get-step ]; then
                samgr_bp_original=f9400fe8
                samgr_probe_log="$root/samgr-get-probe.log"
            else
                samgr_bp_original=f9401be8
                samgr_probe_log="$root/samgr-query-probe.log"
            fi
            H7_MULTITHREAD=1 H7_ATTACH_PID="$samgr_pid" H7_BP_ORIGINAL="$samgr_bp_original" \\
                timeout -k 2 25 chroot "$root" /composer_syscalls \\
                /h7_samgr_identity \\
                > "$samgr_probe_log" 2>&1 &
            samgr_trace_pid=$!
            sleep 2
            timeout -k 2 12 chroot "$root" /composer_syscalls \\
                /rs_connect_to_render_linked_probe \\
                > "$root/render-permission-client.log" 2>&1 || client_rc=$?
'''
new2 = '''        if [ "$phase" = samgr-entry-step ] || [ "$phase" = samgr-getentry-step ]; then
            "$helper" -b "$root/lib64/samgr-proxy-generic-probe.so" \\
                "$root/lib64/libsamgr_proxy.z.so"
            timeout -k 2 12 chroot "$root" /composer_syscalls \\
                /rs_connect_to_render_linked_probe \\
                > "$root/render-permission-client.log" 2>&1 || client_rc=$?
        elif [ "$phase" = samgr-query-step ] || [ "$phase" = samgr-get-step ]; then
            "$helper" -b "$root/lib64/samgr-proxy-generic-probe.so" \\
                "$root/lib64/libsamgr_proxy.z.so"
            if [ "$phase" = samgr-get-step ]; then
                samgr_bp_original=f9400fe8
                samgr_probe_log="$root/samgr-get-probe.log"
            else
                samgr_bp_original=f9401be8
                samgr_probe_log="$root/samgr-query-probe.log"
            fi
            H7_MULTITHREAD=1 H7_ATTACH_PID="$samgr_pid" H7_BP_ORIGINAL="$samgr_bp_original" \\
                timeout -k 2 25 chroot "$root" /composer_syscalls \\
                /h7_samgr_identity \\
                > "$samgr_probe_log" 2>&1 &
            samgr_trace_pid=$!
            sleep 2
            timeout -k 2 12 chroot "$root" /composer_syscalls \\
                /rs_connect_to_render_linked_probe \\
                > "$root/render-permission-client.log" 2>&1 || client_rc=$?
'''
assert s.count(old2) == 1, s.count(old2)
s = s.replace(old2, new2)
p.write_text(s)
print('patched')
