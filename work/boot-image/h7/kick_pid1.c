/* kick_pid1.c - LD_PRELOAD helper for H7 PID1.
 *
 * The DBY kernel arms a PMIC watchdog through the "hungtask userlist"
 * mechanism: PID1 must write "kick" to /sys/kernel/hungtask/userlist
 * every <30 s, otherwise the PMIC barks and the device hard-resets.
 * H7's init kicks a different interface (/proc/sys/hguard/user_list) which
 * this kernel does not have, so we interpose the libc wait primitives H7
 * init calls from its main thread and write the kick ourselves.
 */
typedef long i64;
static inline i64 sys3(long n, i64 a, i64 b, i64 c) {
    register i64 x8 __asm__("x8") = n;
    register i64 x0 __asm__("x0") = a;
    register i64 x1 __asm__("x1") = b;
    register i64 x2 __asm__("x2") = c;
    __asm__ volatile("svc #0" : "+r"(x0) : "r"(x8), "r"(x1), "r"(x2) : "memory");
    return x0;
}
static inline i64 sys4(long n, i64 a, i64 b, i64 c, i64 d) {
    register i64 x8 __asm__("x8") = n;
    register i64 x0 __asm__("x0") = a;
    register i64 x1 __asm__("x1") = b;
    register i64 x2 __asm__("x2") = c;
    register i64 x3 __asm__("x3") = d;
    __asm__ volatile("svc #0" : "+r"(x0) : "r"(x8), "r"(x1), "r"(x2), "r"(x3) : "memory");
    return x0;
}
static inline i64 sys1(long n, i64 a) {
    register i64 x8 __asm__("x8") = n;
    register i64 x0 __asm__("x0") = a;
    __asm__ volatile("svc #0" : "+r"(x0) : "r"(x8) : "memory");
    return x0;
}
#define SYS_openat 56
#define SYS_write 64
#define SYS_close 57
#define SYS_fsync 82
#define SYS_getpid 172
#define AT_FDCWD (-100)
#define O_WRONLY 1

static int g_fd = -2;

static void kick(void) {
    if (sys1(SYS_getpid, 0) != 1) return;
    if (g_fd == -2) {
        g_fd = (int)sys4(SYS_openat, AT_FDCWD, (i64)"/sys/kernel/hungtask/userlist", O_WRONLY, 0);
        if (g_fd < 0) g_fd = -1;
    }
    if (g_fd >= 0) {
        sys3(SYS_write, g_fd, (i64)"kick", 4);
        sys1(SYS_fsync, g_fd);
    }
}

extern void *dlsym(void *handle, const char *symbol);
typedef void *(*dlsym_fn)(void *, const char *);
#define RTLD_NEXT ((void *)-1L)

/* one-shot marker so we can verify the library was actually loaded */
__attribute__((constructor)) static void kick_pid1_loaded(void) {
    int fd = (int)sys4(SYS_openat, AT_FDCWD, (i64)"/dev/kmsg", O_WRONLY, 0);
    if (fd >= 0) {
        sys3(SYS_write, fd, (i64)"H7KICK loaded\n", 14);
        sys1(SYS_close, fd);
    }
}

typedef int (*epoll_wait_fn)(int, void *, int, int);
typedef int (*poll_fn)(void *, unsigned long, int);
typedef int (*ppoll_fn)(void *, unsigned long, const void *, const void *);
typedef int (*nanosleep_fn)(const void *, void *);

int epoll_wait(int epfd, void *events, int maxevents, int timeout) {
    kick();
    epoll_wait_fn real = (epoll_wait_fn)((dlsym_fn)dlsym)(RTLD_NEXT, "epoll_wait");
    if (real) return real(epfd, events, maxevents, timeout);
    return -1;
}
int poll(void *fds, unsigned long nfds, int timeout) {
    kick();
    poll_fn real = (poll_fn)((dlsym_fn)dlsym)(RTLD_NEXT, "poll");
    if (real) return real(fds, nfds, timeout);
    return -1;
}
int ppoll(void *fds, unsigned long nfds, const void *tmo, const void *sigmask) {
    kick();
    ppoll_fn real = (ppoll_fn)((dlsym_fn)dlsym)(RTLD_NEXT, "ppoll");
    if (real) return real(fds, nfds, tmo, sigmask);
    return -1;
}
int nanosleep(const void *req, void *rem) {
    kick();
    nanosleep_fn real = (nanosleep_fn)((dlsym_fn)dlsym)(RTLD_NEXT, "nanosleep");
    if (real) return real(req, rem);
    return -1;
}
