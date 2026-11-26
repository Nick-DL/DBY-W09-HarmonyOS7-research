from pathlib import Path
p = Path(r"D:\MatePad11\HarmonyOS7-DBY-W09\work\run_samgr_permission_device.sh")
s = p.read_text(encoding="utf-8")
orig = s

# phase lists
s = s.replace('|| [ "$phase" = samgr-query-step ] || [ "$phase" = samgr-token ]',
              '|| [ "$phase" = samgr-query-step ] || [ "$phase" = samgr-get-step ] || [ "$phase" = samgr-token ]')
s = s.replace('|| [ "$phase" = samgr-query-step ] || [ "$phase" = token ]',
              '|| [ "$phase" = samgr-query-step ] || [ "$phase" = samgr-get-step ] || [ "$phase" = token ]')

# source selection
anchor = '''if [ "$phase" = samgr-query-step ]; then
    samgr_source=/data/local/tmp/h7-samgr-query-probe
fi
'''
addition = anchor + '''if [ "$phase" = samgr-get-step ]; then
    samgr_source=/data/local/tmp/h7-samgr-get-sa-probe
fi
'''
assert anchor in s
s = s.replace(anchor, addition)

# sha print
s = s.replace('if [ "$phase" = samgr-query-step ]; then\n    sha256sum "$root/system/bin/samgr"',
              'if [ "$phase" = samgr-query-step ] || [ "$phase" = samgr-get-step ]; then\n    sha256sum "$root/system/bin/samgr"')

# client branch phase list
s = s.replace('|| [ "$phase" = client-proxy-remote ] || [ "$phase" = samgr-query-step ]; then',
              '|| [ "$phase" = client-proxy-remote ] || [ "$phase" = samgr-query-step ] || [ "$phase" = samgr-get-step ]; then')

old_branch = '''        if [ "$phase" = samgr-query-step ]; then
            "$helper" -b "$root/lib64/samgr-proxy-generic-probe.so" \\
                "$root/lib64/libsamgr_proxy.z.so"
            H7_MULTITHREAD=1 H7_ATTACH_PID="$samgr_pid" H7_BP_ORIGINAL=f9401be8 \\
                timeout -k 2 25 chroot "$root" /composer_syscalls \\
                /h7_samgr_identity \\
                > "$root/samgr-query-probe.log" 2>&1 &
            samgr_trace_pid=$!
'''
new_branch = '''        if [ "$phase" = samgr-query-step ] || [ "$phase" = samgr-get-step ]; then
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
'''
assert old_branch in s
s = s.replace(old_branch, new_branch)

# final grep
old_tail = '''if [ "$phase" = samgr-query-step ]; then
    echo '=== SAMgr query probe ==='
    grep -aE 'TRACE (breakpoint|instruction|final)|FAULT' \\
        "$root/samgr-query-probe.log" | tail -40 || true
fi
'''
new_tail = old_tail + '''if [ "$phase" = samgr-get-step ]; then
    echo '=== SAMgr GetSystemAbility probe ==='
    grep -aE 'TRACE (breakpoint|instruction|final)|FAULT' \\
        "$root/samgr-get-probe.log" | tail -40 || true
fi
'''
assert old_tail in s
s = s.replace(old_tail, new_tail)

assert s != orig
p.write_text(s, encoding="utf-8")
print("patched", len(s))
