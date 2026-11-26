#!/bin/bash
# v58: disable trace_lite spam (/cache/h7hook.log 22MB) + truncate it;
# add /proc/net/unix dump to snapshots (map init socket fds to peers).
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v57.c" "$H/h7_preinit_v58.c"
python3 - "$H/h7_preinit_v58.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# 1) LD_PRELOAD without trace_lite
old = 'envp[2] = (char *)"LD_PRELOAD=/system/lib64/trace_lite.so:/system/lib64/reboot_trap.so:/system/lib64/kick_pid1.so";'
assert old in s
s = s.replace(old, 'envp[2] = (char *)"LD_PRELOAD=/system/lib64/reboot_trap.so:/system/lib64/kick_pid1.so";', 1)

# 2) truncate stale h7hook.log right after cache mount
anchor = '    mlog("mount cache", mount_retry("/dev/sda10", "/mnt/cache", "ext4", 0, 0, "mount cache"));'
assert anchor in s
s = s.replace(anchor, anchor + '''
    {
        int hf = open_wr("/mnt/cache/h7hook.log");
        if (hf >= 0) { sys1(SYS_close, hf); mlog("truncated h7hook.log", 1); }
    }''', 1)

# 3) snapshot: dump /proc/net/unix every 20s
anchor2 = 'static void dump_child_stacks(int snap) {'
helper = '''/* dump /proc/net/unix so init socket fds can be mapped to peers */
static void dump_net_unix(int snap) {
    if (snap < 0) return;
    write_cstr(snap, "=== NET UNIX ===\\n");
    int f = open_rd("/proc/net/unix");
    if (f < 0) { write_cstr(snap, " <open-fail>\\n"); return; }
    char b[512];
    i64 total = 0;
    for (;;) {
        i64 n = sys3(SYS_read, f, (i64)b, 500);
        if (n <= 0) break;
        sys3(SYS_write, snap, (i64)b, n);
        total += n;
        if (total > 6000) break;
    }
    sys1(SYS_close, f);
    write_cstr(snap, "\\n");
}

'''
s = s.replace(anchor2, helper + anchor2, 1)

anchor3 = '            if ((elapsed_ms % 10000) == 0 && snap >= 0) dump_pid1_fds(snap);'
assert anchor3 in s
s = s.replace(anchor3, anchor3 + '\n            if ((elapsed_ms % 20000) == 0 && snap >= 0) dump_net_unix(snap);', 1)
p.write_text(s)
print("v58 written")
PY
grep -n 'LD_PRELOAD=/system\|truncated h7hook\|dump_net_unix' "$H/h7_preinit_v58.c" | head
