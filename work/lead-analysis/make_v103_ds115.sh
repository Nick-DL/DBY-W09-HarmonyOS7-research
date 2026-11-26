#!/bin/bash
# v103: ptrace tracer can SKIP openat() calls whose path contains "libhdi" (x8=-1 trick)
# to test whether loading hdi libs is what triggers the reset.
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
python3 - "$H/ptrace_block.h" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# 1) store last path in a global + helpers
old = '''static i64 g_pt_pid = -1;
static void ptlog_path(i64 addr)'''
assert old in s
new = '''static i64 g_pt_pid = -1;
static char g_pt_lastpath[96];
static int pt_has(const char *hay, const char *needle)
{
    for (int i = 0; hay[i]; i++) {
        int k = 0;
        while (needle[k] && hay[i + k] == needle[k]) k++;
        if (!needle[k]) return 1;
    }
    return 0;
}
static void ptlog_path(i64 addr)'''
s = s.replace(old, new, 1)

# 2) record path into g_pt_lastpath inside ptlog_path (after successful read loop)
old2 = '''    for (int i = 0; i < got && i < 90; i++) { if (s[i] == 0) break; n++; }'''
assert old2 in s
s = s.replace(old2, old2 + '''
    for (int i = 0; i < 95; i++) g_pt_lastpath[i] = 0;
    for (int i = 0; i < n && i < 95; i++) g_pt_lastpath[i] = s[i];''', 1)

# 3) add setregs helper after pt_getregs
old3 = '''static void ptrace_render_launch(void)'''
assert old3 in s
setregs = '''static int pt_setregs(i64 pid, struct pt_regs64 *rg)
{
    struct pt_iov iov;
    iov.base = (void *)rg;
    iov.len = (i64)sizeof(*rg);
    i64 r = sys4(117 /*ptrace*/, 0x4205 /*PTRACE_SETREGSET*/, pid, 1, (i64)&iov);
    return (int)r;
}

''' + old3
s = s.replace(old3, setregs, 1)

# 4) in loop: after path logging, skip libhdi openat
old4 = '''                if (nr == 56 || nr == 59 || nr == 322 || nr == 78 || nr == 80) {
                    ptlog_path(rg.r[1]);
                } else if (nr == 221) {'''
assert old4 in s
new4 = '''                if (nr == 56 || nr == 59 || nr == 322 || nr == 78 || nr == 80) {
                    ptlog_path(rg.r[1]);
                    if (nr == 56 && pt_has(g_pt_lastpath, "libhdi")) {
                        ptlog("SKIP", 56, rg.r[1], 0, 0, 0, 0);
                        rg.r[8] = -1;
                        pt_setregs(rpid, &rg);
                    }
                } else if (nr == 221) {'''
s = s.replace(old4, new4, 1)
p.write_text(s)
print("v103 skip-libhdi patched")
PY
grep -n 'SKIP\|pt_setregs\|g_pt_lastpath' "$H/ptrace_block.h" | head

cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09
cp "$H/h7_preinit_v102.c" "$H/h7_preinit_v103.c"
bash work/harness-v2/tools/build_probe_image.sh --tag ds115 \
  --plan work/lead-analysis/plans/ds84.txt --deadman 150 \
  --base work/boot-image/h7/h7_preinit_v103.c 2>&1 | tail -4
