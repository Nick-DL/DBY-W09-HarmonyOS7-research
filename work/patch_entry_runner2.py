from pathlib import Path
p = Path('work/run_samgr_permission_device.sh')
b = p.read_bytes().replace(b'\r\n', b'\n')
s = b.decode()
old = '''    if [ "$phase" = samgr-entry-step ]; then
        early_samgr_probe_log="$root/samgr-entry-probe.log"
    else
        early_samgr_probe_log="$root/samgr-getentry-probe.log"
    fi
    : > "$early_samgr_probe_log"
    H7_MULTITHREAD=1 H7_ATTACH_PID="$samgr_pid" H7_BP_ORIGINAL=7f2303d5 \\
'''
new = '''    if [ "$phase" = samgr-entry-step ]; then
        early_samgr_probe_log="$root/samgr-entry-probe.log"
        early_bp_original=d10203ff
    else
        early_samgr_probe_log="$root/samgr-getentry-probe.log"
        early_bp_original=d101c3ff
    fi
    : > "$early_samgr_probe_log"
    H7_MULTITHREAD=1 H7_ATTACH_PID="$samgr_pid" H7_BP_ORIGINAL="$early_bp_original" \\
'''
assert s.count(old) == 1, s.count(old)
s = s.replace(old, new)
p.write_bytes(s.encode())
print('patched', len(s))
