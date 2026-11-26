/* Compare the WKI init service discovery path to the raw Linux ABI. */
#include "syscalls.h"

extern "C" {
int stat(const char *, void *);
int open(const char *, int, ...);
int close(int);
int printf(const char *, ...);
int *__errno_location();
int __libc_start_main(int (*)(int, char **, char **), int, char **, void *, void *, void *);
}

static int check_paths(const char *label)
{
    const char *paths[] = {"/bin/init", "/system/bin/init", "/lib/ld-musl-aarch64.so.1",
                           "/system/bin/samgr", "/system/bin/hdf_devmgr", "/system/bin/render_service",
                           "/system/bin/sa_main", "/system/bin/param", "/system/etc/init/access_token.cfg"};
    int failed = 0;
    for (auto path : paths) {
        alignas(16) unsigned char raw_stat[256]{};
        alignas(16) unsigned char libc_stat[256]{};
        const long raw = dby_syscall6(79, -100, (long)path, (long)raw_stat, 0, 0, 0);
        const int result = stat(path, libc_stat);
        const int stat_errno = result == 0 ? 0 : *__errno_location();
        const int fd = open(path, DBY_O_CLOEXEC);
        const int open_errno = fd >= 0 ? 0 : *__errno_location();
        if (fd >= 0)
            close(fd);
        printf("PATH_CHECK %s %s raw=%ld stat=%d errno=%d open_errno=%d\n",
               label, path, raw, result, stat_errno, open_errno);
        failed |= raw != 0 || result != 0 || open_errno != 0;
    }
    return failed;
}

static void check_self_identity()
{
    constexpr unsigned long get_self_token = 0x80084101;
    const int fd = open("/dev/access_token_id", DBY_O_CLOEXEC);
    if (fd < 0) {
        printf("SELF_IDENTITY open_errno=%d\n", *__errno_location());
        return;
    }
    uint64_t token = 0;
    const int rc = dby_ioctl(fd, get_self_token, &token);
    close(fd);
    printf("SELF_IDENTITY ioctl=%d present=%d\n", rc, rc == 0 && token != 0);
}

static int run(int, char **, char **)
{
    printf("PROBE_PID %ld\n", dby_syscall6(172, 0, 0, 0, 0, 0, 0));
    check_self_identity();
    int result = check_paths("root");
    unsigned groups[] = {1000, 3009, 1065};
    if (dby_syscall6(159, 3, (long)groups, 0, 0, 0, 0) ||
        dby_syscall6(149, 5555, 5555, 5555, 0, 0, 0) ||
        dby_syscall6(147, 5555, 5555, 5555, 0, 0, 0))
        return 2;
    return result | check_paths("samgr-unix-id");
}

extern "C" void runtime_start(unsigned long *stack)
{
    __libc_start_main(run, stack[0], (char **)(stack + 1), nullptr, nullptr, nullptr);
    __builtin_trap();
}
