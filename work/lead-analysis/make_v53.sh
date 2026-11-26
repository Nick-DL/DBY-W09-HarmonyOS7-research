#!/bin/bash
# v53: same as v52 but the kill target set comes from /killer-target.txt
# (single comm prefix; empty = default four). Enables fast variant packing.
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v52.c" "$H/h7_preinit_v53.c"
python3 - "$H/h7_preinit_v53.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# replace comm_target with file-driven version
start = s.index('static int comm_target(const char *c) {')
end = s.index('static void svc_killer(void) {')
new = '''static char g_kill_target[40];
static int comm_target(const char *c) {
    if (g_kill_target[0]) {
        i64 k = 0;
        while (g_kill_target[k] && c[k] && g_kill_target[k] == c[k]) k++;
        return (g_kill_target[k] == 0) ? 1 : 0;
    }
    const char *t[4];
    t[0] = "hilogd";
    t[1] = "hmos_cust_carri";
    t[2] = "watchdog_servic";
    t[3] = "OS_FFRT";
    for (int i = 0; i < 4; i++) {
        i64 k = 0;
        const char *q = t[i];
        while (q[k] && c[k] && q[k] == c[k]) k++;
        if (!q[k]) return 1;
    }
    return 0;
}

'''
s = s[:start] + new + s[end:]

# read target file at killer start (before sleep)
old = 'static void svc_killer(void) {\n    sleep_s(13);'
assert old in s
new2 = '''static void svc_killer(void) {
    {
        int tf = open_rd("/killer-target.txt");
        if (tf >= 0) {
            char tb[40];
            i64 r = sys3(SYS_read, tf, (i64)tb, 39);
            sys1(SYS_close, tf);
            if (r > 0) {
                i64 m = 0;
                while (m < r && tb[m] != '\\n' && tb[m] != '\\r') m++;
                tb[m] = 0;
                for (i64 x = 0; x <= m && x < 40; x++) g_kill_target[x] = tb[x];
            }
        }
    }
    sleep_s(13);'''
s = s.replace(old, new2, 1)
p.write_text(s)
print("v53 written")
PY
grep -n 'killer-target' "$H/h7_preinit_v53.c" | head
