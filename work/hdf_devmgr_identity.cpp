/* Reproduce the donor hdf_devmgr Unix identity in the isolated test root. */
#include "syscalls.h"

extern "C" void runtime_start(unsigned long *stack)
{
    auto argv = reinterpret_cast<char **>(stack + 1);
    char **env = argv + stack[0] + 1;
    unsigned groups[] = {3009, 3066, 1065};
    constexpr int uid = 3044;
    if (dby_syscall6(159, 3, (long)groups, 0, 0, 0, 0) != 0 ||
        dby_syscall6(149, uid, uid, uid, 0, 0, 0) != 0 ||
        dby_syscall6(147, uid, uid, uid, 0, 0, 0) != 0)
        dby_exit(120);
    char path[] = "/system/bin/hdf_devmgr";
    char *arguments[] = {path, nullptr};
    dby_syscall6(221, (long)path, (long)arguments, (long)env, 0, 0, 0);
    dby_exit(123);
}
