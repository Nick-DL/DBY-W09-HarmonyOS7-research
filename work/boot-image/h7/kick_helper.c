/*
 * h7kick_helper.c - LD_PRELOAD constructor for the donor HarmonyOS init.
 *
 * The Huawei kernel monitors PID 1 through /sys/kernel/hungtask/userlist: PID1
 * must write "kick" to that file at least every 30 s, otherwise the PMIC
 * watchdog barks/snarls and resets the device ~22 s after boot. The donor H7
 * init does not do this, so this library (loaded via LD_PRELOAD into PID1 only)
 * starts a thread inside the PID1 process that writes "kick" every 4 s.
 *
 * Built freestanding (-nostdlib) against raw aarch64 syscalls.
 */
typedef long i64;

#define AT_FDCWD (-100)
#define O_WRONLY 1

#define SYS_write 64
#define SYS_openat 56
#define SYS_close 57
#define SYS_nanosleep 101
#define SYS_getpid 172
#define SYS_clone 220
#define SYS_mmap 222
#define SYS_exit 93

#define CLONE_VM 0x00000100
#define CLONE_FS 0x00000200
#define CLONE_FILES 0x00000400
#define CLONE_SIGHAND 0x00000800
#define CLONE_THREAD 0x00010000
#define CLONE_SYSVSEM 0x00040000

static inline i64 sys6(long n, i64 a, i64 b, i64 c, i64 d, i64 e, i64 f) {
    register i64 x8 asm("x8") = n;
    register i64 x0 asm("x0") = a;
    register i64 x1 asm("x1") = b;
    register i64 x2 asm("x2") = c;
    register i64 x3 asm("x3") = d;
    register i64 x4 asm("x4") = e;
    register i64 x5 asm("x5") = f;
    asm volatile("svc #0" : "+r"(x0) : "r"(x8), "r"(x1), "r"(x2), "r"(x3), "r"(x4), "r"(x5) : "memory");
    return x0;
}

static void kick_once(void) {
    int fd = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/sys/kernel/hungtask/userlist", O_WRONLY, 0, 0, 0);
    if (fd < 0) return;
    sys6(SYS_write, fd, (i64)"kick", 4, 0, 0, 0);
    sys6(SYS_close, fd, 0, 0, 0, 0, 0);
}

static void kick_loop(void) {
    for (;;) {
        kick_once();
        i64 ts[2];
        ts[0] = 4;      /* seconds */
        ts[1] = 0;      /* nanoseconds */
        sys6(SYS_nanosleep, (i64)ts, 0, 0, 0, 0, 0);
    }
}

static void kmsg_log(const char *s) {
    int fd = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/dev/kmsg", 1 /*O_WRONLY*/, 0, 0, 0);
    if (fd < 0) return;
    i64 n = 0; while (s[n]) n++;
    sys6(SYS_write, fd, (i64)s, n, 0, 0, 0);
    sys6(SYS_close, fd, 0, 0, 0, 0, 0);
}

static void log_hex(const char *pfx, i64 v) {
    char b[96]; int i = 0;
    while (*pfx) b[i++] = *pfx++;
    const char *hex = "0123456789abcdef";
    if (v < 0) { b[i++] = '-'; v = -v; }
    if (v == 0) b[i++] = '0';
    char t[24]; int n = 0;
    while (v > 0) { t[n++] = hex[v & 15]; v >>= 4; }
    while (n > 0) b[i++] = t[--n];
    b[i++] = '\n';
    b[i] = 0;
    kmsg_log(b);
}

/* Intercept reboot paths of the donor init: if the donor init decides to
 * reboot (e.g. startup_failed -> ExecReboot), log it instead of resetting so
 * that we can keep observing the boot. */
int reboot(int cmd) {
    log_hex("H7HOOK: reboot(cmd) intercepted, cmd=", (i64)cmd);
    return 0;
}

long syscall(long n, ...) {
    __builtin_va_list ap;
    __builtin_va_start(ap, n);
    i64 a1 = __builtin_va_arg(ap, i64);
    i64 a2 = __builtin_va_arg(ap, i64);
    i64 a3 = __builtin_va_arg(ap, i64);
    i64 a4 = __builtin_va_arg(ap, i64);
    i64 a5 = __builtin_va_arg(ap, i64);
    i64 a6 = __builtin_va_arg(ap, i64);
    __builtin_va_end(ap);
    if (n == 142) { /* SYS_reboot */
        log_hex("H7HOOK: syscall(SYS_reboot) intercepted, cmd=", a3);
        return 0;
    }
    register i64 x8 asm("x8") = n;
    register i64 x0 asm("x0") = a1;
    register i64 x1 asm("x1") = a2;
    register i64 x2 asm("x2") = a3;
    register i64 x3 asm("x3") = a4;
    register i64 x4 asm("x4") = a5;
    register i64 x5 asm("x5") = a6;
    asm volatile("svc #0" : "+r"(x0) : "r"(x8), "r"(x1), "r"(x2), "r"(x3), "r"(x4), "r"(x5) : "memory");
    return x0;
}

__attribute__((constructor)) static void h7kick_start(void) {
    kmsg_log("H7HOOK: preload loaded\n");
    if (sys6(SYS_getpid, 0, 0, 0, 0, 0, 0) != 1) return;  /* only PID1 */
    /* 64 KiB thread stack */
    i64 st = sys6(SYS_mmap, 0, 65536, 3 /*RW*/, 0x22 /*PRIVATE|ANON*/, -1, 0);
    if (st <= 0) return;
    i64 flags = CLONE_VM | CLONE_FS | CLONE_FILES | CLONE_SIGHAND | CLONE_THREAD | CLONE_SYSVSEM;
    i64 r = sys6(SYS_clone, flags, st + 65536, 0, 0, 0, 0);
    if (r == 0) {            /* child (thread) */
        kick_loop();
        sys6(SYS_exit, 0, 0, 0, 0, 0, 0);
    }
    kick_once();             /* also kick once from the main thread */
}
