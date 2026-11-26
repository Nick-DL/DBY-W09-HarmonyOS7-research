#!/bin/bash
# Patch h7lab: add 'h7lab trace <cmd>' - ptrace syscall tracer inside the lab.
set -eu
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/h7lab
python3 - <<'PY'
import pathlib
p = pathlib.Path('h7lab.c')
s = p.read_text()

if 'static int cmd_trace' in s:
    print('already patched'); raise SystemExit

code = r'''
/* ---------- syscall tracer (PTRACE_SYSCALL) ---------- */
struct pregs { i64 r[31]; i64 sp; i64 pc; i64 pstate; };
struct piovec { void *base; i64 len; };

static const char *sysname(i64 nr)
{
    switch (nr) {
    case 25: return "fcntl"; case 29: return "ioctl"; case 39: return "umount2";
    case 40: return "mount"; case 49: return "chdir"; case 51: return "chroot";
    case 56: return "openat"; case 57: return "close"; case 61: return "getdents64";
    case 62: return "lseek"; case 63: return "read"; case 64: return "write";
    case 78: return "readlinkat"; case 79: return "fstatat"; case 82: return "fsync";
    case 93: return "exit"; case 94: return "exit_group"; case 98: return "futex";
    case 101: return "nanosleep"; case 117: return "ptrace"; case 129: return "kill";
    case 198: return "socket"; case 200: return "bind"; case 201: return "listen";
    case 202: return "accept"; case 203: return "connect"; case 206: return "sendto";
    case 207: return "recvfrom"; case 208: return "setsockopt"; case 209: return "getsockopt";
    case 210: return "shutdown"; case 211: return "sendmsg"; case 212: return "recvmsg";
    case 215: return "munmap"; case 220: return "clone"; case 221: return "execve";
    case 222: return "mmap"; case 226: return "mprotect"; case 278: return "getrandom";
    default: return "?";
    }
}

static int ptrace_regs(i64 pid, struct pregs *rg)
{
    struct piovec iov;
    iov.base = (void *)rg; iov.len = (i64)sizeof(*rg);
    for (i64 k = 0; k < (i64)sizeof(*rg); k++) ((char *)rg)[k] = 0;
    return (int)SY4(117 /*ptrace*/, 0x4204 /*PTRACE_GETREGSET*/, pid, 1 /*NT_PRSTATUS*/, (i64)&iov);
}

static i64 trace_mem_read(i64 pid, i64 addr, char *buf, i64 cap)
{
    static char mp[48]; static int mfd = -1;
    if (mfd < 0) {
        scopy(mp, "/proc/"); { char b[24]; u2s(b, (u64)pid); scat(mp, b); } scat(mp, "/mem");
        mfd = open_rd(mp);
    }
    if (mfd < 0 || addr <= 0x10000) return -1;
    i64 n = SY4(67 /*pread64*/, mfd, (i64)buf, cap - 1, addr);
    if (n <= 0) { SY1(SYS_close, mfd); mfd = -1; return -1; }
    buf[n] = 0;
    for (i64 i = 0; i < n; i++) if (buf[i] == 0) { n = i; break; }
    return n;
}

static void trace_emit(const char *tag, i64 nr, struct pregs *rg)
{
    char line[320]; int k = 0;
    const char *nm = sysname(nr);
    for (const char *q = tag; *q; q++) line[k++] = *q;
    line[k++] = ' ';
    for (const char *q = nm; *q; q++) line[k++] = *q;
    line[k++] = '(';
    for (int i = 0; i < 4; i++) {
        char nb[24]; i2s(nb, rg->r[i]);
        if (i) { line[k++] = ','; line[k++] = ' '; }
        for (const char *q = nb; *q; q++) line[k++] = *q;
    }
    line[k++] = ')'; line[k++] = '\n';
    write_n(1, line, k);
}

static int cmd_trace(char *const *argv)
{
    if (!argv[0]) { print2("usage: h7lab trace <cmd> [args...]", 0); return 1; }
    i64 sup = enter_lab();
    if (sup < 0) return 1;
    i64 pid = SY6(SYS_clone, 17, 0, 0, 0, 0, 0);
    if (pid == 0) {
        SY4(117, 0, 0, 0, 0);              /* PTRACE_TRACEME */
        SY2(SYS_kill, SY1(SYS_getpid, 0), 19 /*SIGSTOP*/);
        SY1(SYS_chroot, (i64)LAB_USR);
        SY1(SYS_chdir, (i64)"/");
        SY3(SYS_execve, (i64)argv[0], (i64)argv, (i64)envp_fixed);
        writes(2, "trace: exec failed\n");
        SY1(SYS_exit_group, 127);
    }
    int st = 0;
    SY4(SYS_wait4, pid, (i64)&st, 0, 0);
    struct pregs rg;
    i64 stops = 0, lines = 0;
    const i64 maxlines = 6000;
    for (;;) {
        SY4(117, 24 /*PTRACE_SYSCALL*/, pid, 0, 0);
        st = 0;
        i64 w = SY4(SYS_wait4, pid, (i64)&st, 0, 0);
        if (w <= 0) break;
        int stopped = ((st & 0xff) == 0x7f);
        if (!stopped) {
            char b[96]; scopy(b, "trace: child status 0x"); { char nb[24]; u2s(nb, (u64)st); scat(b, nb); } print2(b, 0);
            break;
        }
        int sig = (st >> 8) & 0xff;
        if (sig != 0 && sig != 5) {
            char b[64]; scopy(b, "trace: signal "); { char nb[16]; u2s(nb, (u64)sig); scat(b, nb); } print2(b, 0);
            continue;
        }
        if (ptrace_regs(pid, &rg) != 0) continue;
        i64 entry = (stops % 2) == 0;
        stops++;
        if (entry) {
            i64 nr = rg.r[8];
            if (lines < maxlines) trace_emit("SYSCALL", nr, &rg);
            lines++;
            if (nr == 56 || nr == 221 || nr == 78) {
                char sb[160];
                if (trace_mem_read(pid, rg.r[1], sb, sizeof(sb)) > 0) {
                    writes(1, "    path: "); writes(1, sb); writes(1, NL);
                }
            } else if (nr == 203) {
                char sa[160];
                if (trace_mem_read(pid, rg.r[1], sa, sizeof(sa)) > 2) {
                    if ((unsigned char)sa[0] == 1 /*AF_UNIX*/) { writes(1, "    sun_path: "); writes(1, sa + 2); writes(1, NL); }
                }
            }
        }
    }
    char b[96]; scopy(b, "trace: done, syscalls="); { char nb[24]; u2s(nb, (u64)(lines)); scat(b, nb); } print2(b, 0);
    return 0;
}

'''
anchor = '/* ---------- entry ---------- */'
assert anchor in s
s = s.replace(anchor, code + anchor, 1)

# dispatcher hook
old = '    else if (scmp(cmd, "killall") == 0) {'
new = '''    else if (scmp(cmd, "trace") == 0) rc = cmd_trace(&g_argv[2]);
    else if (scmp(cmd, "killall") == 0) {'''
assert old in s
s = s.replace(old, new, 1)
s = s.replace('commands: up down status ps exec spawn stop tail svc killall sh mounts shadow\\n',
              'commands: up down status ps exec spawn stop tail svc killall sh mounts shadow trace\\n')
p.write_text(s)
print('patched6')
PY
bash build.sh 2>&1 | tail -6
