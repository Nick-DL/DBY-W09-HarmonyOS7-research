#!/bin/bash
# v26: replace children-file scan with /proc/N/stat pid scan (DBY has no children file).
set -eu
BI=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image
cp "$BI/h7/h7_preinit_v25.c" "$BI/h7/h7_preinit_v26.c"
python3 - "$BI/h7/h7_preinit_v26.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

old_start = '            /* v24: init\'s direct children (services) + their comm/cmdline/state */'
old_end = '            }'
i = s.index(old_start)
j = s.index(old_end, i) + len(old_end)
new_block = '''            /* v26: pid scan (DBY procfs has no /proc/1/task/1/children).
             * Every 10 s count all /proc/<pid>/stat entries and dump the
             * processes whose ppid == 1 (init's services). */
            if ((elapsed_ms % 10000) == 0 && snap >= 0) {
                char path[96];
                char b[512];
                i64 total = 0;
                write_cstr(snap, "=== PROCS ===\\n");
                for (i64 pid = 1; pid <= 1200; pid++) {
                    int pi = 0;
                    const char *pre = "/proc/";
                    while (*pre) path[pi++] = *pre++;
                    char num[16]; int ni = 0; i64 q = pid;
                    while (q > 0) { num[ni++] = '0' + (q % 10); q /= 10; }
                    while (ni > 0) path[pi++] = num[--ni];
                    const char *suf = "/stat";
                    while (*suf) path[pi++] = *suf++;
                    path[pi] = 0;
                    i64 n = read_path(path, b, 500);
                    if (n <= 0) continue;
                    total++;
                    /* parse: "pid (comm) S ppid ..." */
                    i64 l = 0, r = -1;
                    for (i64 k = 0; k < n; k++) { if (b[k] == '(') { l = k; break; } }
                    for (i64 k = n - 1; k > l; k--) { if (b[k] == ')') { r = k; break; } }
                    if (l <= 0 || r <= l || r + 3 >= n) continue;
                    char st = b[r + 2];
                    i64 k2 = r + 4;
                    i64 ppid = 0;
                    int got = 0;
                    while (k2 < n && b[k2] >= '0' && b[k2] <= '9') { ppid = ppid * 10 + (b[k2] - '0'); k2++; got = 1; }
                    if (!got) continue;
                    if (ppid == 1 || pid == 1) {
                        write_cstr(snap, " PID ");
                        write_int(snap, pid);
                        write_cstr(snap, " comm=");
                        i64 cl = l + 1, cr2 = r;
                        if (cr2 > cl + 40) cr2 = cl + 40;
                        sys3(SYS_write, snap, (i64)(b + cl), cr2 - cl);
                        write_cstr(snap, " state=");
                        sys3(SYS_write, snap, (i64)&st, 1);
                        write_cstr(snap, " ppid=");
                        write_int(snap, ppid);
                        write_cstr(snap, "\\n");
                    }
                }
                write_cstr(snap, " TOTAL procs=");
                write_int(snap, total);
                write_cstr(snap, "\\n=== LOADAVG ===\\n");
                char lb[128];
                i64 ln = read_path("/proc/loadavg", lb, 127);
                if (ln > 0) sys3(SYS_write, snap, (i64)lb, ln);
                write_cstr(snap, "\\n");
            }'''
s = s[:i] + new_block + s[j:]
p.write_text(s)
print("v26 written")
PY
grep -n 'PROCS\|pid scan' "$BI/h7/h7_preinit_v26.c" | head
