/*
 * syscalls.h - minimal freestanding aarch64 Linux syscall wrappers.
 * No libc: the prototype .so runs inside H7 composer_host/allocator_host and
 * uses these directly; the standalone selftest binary is fully static.
 */
#ifndef DBY_SYSCALLS_H
#define DBY_SYSCALLS_H

#include "oh_abi.h"

#define DBY_SYS_openat 56
#define DBY_SYS_close 57
#define DBY_SYS_ioctl 29
#define DBY_SYS_mmap 222
#define DBY_SYS_munmap 215
#define DBY_SYS_nanosleep 101 // asm-generic: 115 is clock_nanosleep, a different ABI
#define DBY_SYS_write 64
#define DBY_SYS_read 63
#define DBY_SYS_exit_group 94
#define DBY_SYS_fcntl 25

#define DBY_O_RDWR 02
#define DBY_O_CLOEXEC 02000000
#define DBY_O_CREAT 0100
#define DBY_PROT_READ 1
#define DBY_PROT_WRITE 2
#define DBY_MAP_SHARED 1
#define DBY_MAP_PRIVATE 2
#define DBY_F_GETFD 1
#define DBY_FD_CLOEXEC 1

static inline long dby_syscall6(long n, long a, long b, long c, long d, long e, long f)
{
    register long x8 __asm__("x8") = n;
    register long x0 __asm__("x0") = a;
    register long x1 __asm__("x1") = b;
    register long x2 __asm__("x2") = c;
    register long x3 __asm__("x3") = d;
    register long x4 __asm__("x4") = e;
    register long x5 __asm__("x5") = f;
    __asm__ volatile("svc #0" : "+r"(x0) : "r"(x8), "r"(x1), "r"(x2), "r"(x3), "r"(x4), "r"(x5) : "memory");
    return x0;
}

static inline int dby_open(const char *path, int flags, int mode)
{
    return (int)dby_syscall6(DBY_SYS_openat, -100 /*AT_FDCWD*/, (long)path, flags, mode, 0, 0);
}

static inline int dby_close(int fd)
{
    return (int)dby_syscall6(DBY_SYS_close, fd, 0, 0, 0, 0, 0);
}

static inline int dby_ioctl(int fd, unsigned long req, void *arg)
{
    return (int)dby_syscall6(DBY_SYS_ioctl, fd, (long)req, (long)arg, 0, 0, 0);
}

static inline void *dby_mmap(void *addr, size_t len, int prot, int flags, int fd, long off)
{
    long r = dby_syscall6(DBY_SYS_mmap, (long)addr, (long)len, prot, flags, fd, off);
    if (r < 0 && r > -4096) {
        return 0;
    }
    return (void *)r;
}

static inline int dby_munmap(void *addr, size_t len)
{
    return (int)dby_syscall6(DBY_SYS_munmap, (long)addr, (long)len, 0, 0, 0, 0);
}

static inline void dby_sleep_ms(long ms)
{
    /* timespec {tv_sec, tv_nsec} */
    long ts[2];
    ts[0] = ms / 1000;
    ts[1] = (ms % 1000) * 1000000L;
    dby_syscall6(DBY_SYS_nanosleep, (long)ts, 0, 0, 0, 0, 0);
}

static inline long dby_write(int fd, const void *buf, size_t len)
{
    return dby_syscall6(DBY_SYS_write, fd, (long)buf, (long)len, 0, 0, 0);
}

static inline void dby_exit(int code)
{
    dby_syscall6(DBY_SYS_exit_group, code, 0, 0, 0, 0, 0);
    for (;;) {
    }
}

/* tiny string helpers (no libc) */
static inline size_t dby_strlen(const char *s)
{
    size_t n = 0;
    while (s[n]) {
        n++;
    }
    return n;
}

#endif /* DBY_SYSCALLS_H */
