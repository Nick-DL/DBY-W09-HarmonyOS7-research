#include "syscalls.h"

#ifndef H7_RENDER_TOKEN
#define H7_RENDER_TOKEN 671783669UL
#endif
static constexpr unsigned long kRenderToken = H7_RENDER_TOKEN;
static constexpr unsigned long kSetToken = 0x40084102;
static constexpr unsigned long kGetToken = 0x80084101;

extern "C" void runtime_start(unsigned long *stack)
{
    const unsigned long argc = stack[0];
    auto argv = reinterpret_cast<char **>(stack + 1);
    char **env = argv + argc + 1;
    int fd = dby_open("/dev/access_token_id", DBY_O_RDWR | DBY_O_CLOEXEC, 0);
    if (fd < 0) {
        dby_exit(130);
    }
    unsigned long token = kRenderToken;
    if (dby_ioctl(fd, kSetToken, &token) != 0) {
        dby_close(fd);
        dby_exit(131);
    }
    unsigned long readback = 0;
    if (dby_ioctl(fd, kGetToken, &readback) != 0 || readback != kRenderToken) {
        dby_close(fd);
        dby_exit(132);
    }
    dby_close(fd);
    char executable[] = "/system/bin/render_service";
    char *defaultArguments[] = {executable, nullptr};
    char *target = nullptr;
    char **arguments = nullptr;
    if (argc > 1) {
        target = argv[1];
        arguments = argv + 1;
    } else {
        target = executable;
        arguments = defaultArguments;
    }
    dby_syscall6(221, reinterpret_cast<long>(target),
                 reinterpret_cast<long>(arguments), reinterpret_cast<long>(env),
                 0, 0, 0);
    dby_exit(133);
}
