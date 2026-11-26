#include "syscalls.h"

struct BinderDeviceRequest {
    char name[256];
    unsigned char major;
    unsigned char minor;
};
static_assert(sizeof(BinderDeviceRequest) == 258);

extern "C" void runtime_start(unsigned long *stack)
{
    // Allocate one ordinary device on the already-mounted DBY binderfs.
    // This helper has no mount, unlink, or context-manager operations.
    static BinderDeviceRequest request = {"h7-lab-uid5555"};
    const unsigned long argc = stack[0];
    auto argv = reinterpret_cast<char **>(stack + 1);
    if (argc > 1) {
        unsigned i = 0;
        for (; i + 1 < sizeof(request.name) && argv[1][i] != 0; ++i) {
            request.name[i] = argv[1][i];
        }
        request.name[i] = 0;
    }
    int fd = dby_open("/dev/binderfs/binder-control", DBY_O_RDWR | DBY_O_CLOEXEC, 0);
    int status = fd < 0 ? -fd : 0;
    if (fd >= 0) {
        constexpr unsigned long allocate = 0xc1026201;
        int result = dby_ioctl(fd, allocate, &request);
        dby_close(fd);
        if (result < 0) status = -result;
    }
    dby_syscall6(93, status, 0, 0, 0, 0, 0);
    __builtin_trap();
}
