#!/bin/bash
# Patch ptrace_block.h: reopen /proc/<pid>/mem on PATHFAIL (mm changes across execve).
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
python3 - "$H/ptrace_block.h" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# add global pid + reopen on failure inside ptlog_path
old = '''static void ptlog_path(i64 addr)
{
    char s[96]; int n = 0;
    if (addr <= 0x10000) return;
    i64 got = sys4(67 /*pread64*/, pt_memfd, (i64)s, 90, addr);
    if (got <= 0) {
        ptlog("PATHFAIL", got, addr, 0, 0, 0, 0);
        return;
    }'''
assert old in s, "ptlog_path pattern missing"
new = '''static i64 g_pt_pid = -1;
static void ptlog_path(i64 addr)
{
    char s[96]; int n = 0;
    if (addr <= 0x10000) return;
    i64 got = sys4(67 /*pread64*/, pt_memfd, (i64)s, 90, addr);
    if (got <= 0 && g_pt_pid > 0) {
        /* the mm may have changed (execve); reopen and retry once */
        if (pt_memfd >= 0) sys1(SYS_close, pt_memfd);
        pt_open_mem(g_pt_pid);
        got = sys4(67, pt_memfd, (i64)s, 90, addr);
    }
    if (got <= 0) {
        ptlog("PATHFAIL", got, addr, 0, 0, 0, 0);
        return;
    }'''
s = s.replace(old, new, 1)

# set g_pt_pid in tracer and reopen memfd on execve
old2 = '''            pt_open_mem(rpid);
            struct pt_regs64 rg;'''
assert old2 in s
s = s.replace(old2, '''            g_pt_pid = rpid;
            pt_open_mem(rpid);
            struct pt_regs64 rg;''', 1)

old3 = '''                } else if (nr == 221) {
                    ptlog_path(rg.r[0]);
                }'''
assert old3 in s
s = s.replace(old3, '''                } else if (nr == 221) {
                    ptlog_path(rg.r[0]);
                    if (pt_memfd >= 0) sys1(SYS_close, pt_memfd);
                    pt_open_mem(g_pt_pid);
                }''', 1)
p.write_text(s)
print("patched mem reopen")
PY
grep -n 'g_pt_pid\|reopen and retry' "$H/ptrace_block.h" | head

cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09
cp "$H/h7_preinit_v101.c" "$H/h7_preinit_v102.c"
bash work/harness-v2/tools/build_probe_image.sh --tag ds114 \
  --plan work/lead-analysis/plans/ds84.txt --deadman 150 \
  --base work/boot-image/h7/h7_preinit_v102.c 2>&1 | tail -4
