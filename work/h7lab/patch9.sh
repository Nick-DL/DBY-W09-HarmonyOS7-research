#!/bin/bash
# Patch h7lab trace: on SIGBUS/SIGSEGV report si_addr + the /proc/pid/maps line containing it,
# then stop tracing (avoids the re-inject loop).
set -eu
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/h7lab
python3 - <<'PY'
import pathlib
p = pathlib.Path('h7lab.c')
s = p.read_text()

if 'maps_lookup' in s:
    print('already'); raise SystemExit

helper = r'''
static int hexval(int c)
{
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    if (c >= 'A' && c <= 'F') return c - 'A' + 10;
    return -1;
}

/* find the /proc/<pid>/maps line containing addr, print it */
static void maps_lookup(i64 pid, i64 addr)
{
    char p[48]; scopy(p, "/proc/"); { char b[24]; u2s(b, (u64)pid); scat(p, b); } scat(p, "/maps");
    static char buf[131072];
    i64 n = read_file(p, buf, sizeof(buf) - 1);
    if (n <= 0) { writes(1, "    maps: <unreadable>" NL); return; }
    i64 line = 0;
    for (i64 i = 0; i <= n; i++) {
        if (i == n || buf[i] == '\n') {
            i64 j = line;
            i64 lo = 0, hi = 0; int ok = 0, dash = 0;
            for (; j < i; j++) {
                int h = hexval((unsigned char)buf[j]);
                if (h >= 0) { if (!dash) lo = lo * 16 + h; else hi = hi * 16 + h; }
                else if (buf[j] == '-') dash = 1;
                else break;
            }
            if (dash && lo <= (u64)addr && (u64)addr < hi) ok = 1;
            if (ok) {
                writes(1, "    maps: ");
                write_n(1, buf + line, i - line);
                writes(1, NL);
                return;
            }
            line = i + 1;
        }
    }
    writes(1, "    maps: <no mapping found>" NL);
}

static int trace_siginfo(i64 pid, i64 *addr_out)
{
    char si[32];
    for (int i = 0; i < 32; i++) si[i] = 0;
    i64 r = SY4(117 /*ptrace*/, 0x4202 /*PTRACE_GETSIGINFO*/, pid, 0, (i64)si);
    if (r != 0) return -1;
    /* struct siginfo: si_signo@0, si_errno@4, si_code@8, pad@12, si_addr@16 */
    i64 addr = 0;
    for (int i = 0; i < 8; i++) ((char *)&addr)[i] = si[16 + i];
    *addr_out = addr;
    return 0;
}
'''
anchor = 'static int cmd_trace(char *const *argv)'
s = s.replace(anchor, helper + '\n' + anchor, 1)

old = '''        int sig = (st >> 8) & 0xff;
        if (sig != 0 && sig != 5) {
            char b[64]; scopy(b, "trace: signal "); { char nb[16]; u2s(nb, (u64)sig); scat(b, nb); } print2(b, 0);
            continue;
        }'''
new = '''        int sig = (st >> 8) & 0xff;
        if (sig != 0 && sig != 5) {
            char b[96]; scopy(b, "trace: signal "); { char nb[16]; u2s(nb, (u64)sig); scat(b, nb); }
            i64 fa = 0;
            if (trace_siginfo(pid, &fa) == 0) {
                char ab[32]; scopy(ab, " addr=0x"); { char hb[24]; int k = 0; u64 v = (u64)fa; char t[16]; int tz = 0; if (!v) t[tz++] = '0'; while (v) { int d = (int)(v & 15); t[tz++] = (char)(d < 10 ? '0' + d : 'a' + d - 10); v >>= 4; } for (int x = 0; x < tz; x++) hb[k++] = t[tz - 1 - x]; hb[k] = 0; scat(ab, hb); }
                scat(b, ab);
                print2(b, 0);
                maps_lookup(pid, fa);
            } else print2(b, 0);
            SY2(SYS_kill, pid, 9);
            break;
        }'''
assert old in s
s = s.replace(old, new, 1)
p.write_text(s)
print('patched9')
PY
bash build.sh 2>&1 | tail -4
