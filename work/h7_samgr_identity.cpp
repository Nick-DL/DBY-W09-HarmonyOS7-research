#include "syscalls.h"

extern "C" void runtime_start(unsigned long *stack)
{
    const unsigned long argc = stack[0];
    auto argv = reinterpret_cast<char **>(stack + 1);
    char **env = argv + argc + 1;
    bool input = argc == 2 && argv[1][0] == 'i';
    unsigned int samgrGroups[] = {5555, 1000, 3009, 1065};
    unsigned int inputGroups[] = {6696, 5000, 5200, 3033, 5201};
    unsigned int identity = input ? 6696 : 5555;
    auto groups = input ? inputGroups : samgrGroups;
    if (dby_syscall6(159, input ? 5 : 4, reinterpret_cast<long>(groups), 0, 0, 0, 0) < 0)
        dby_syscall6(93, 120, 0, 0, 0, 0, 0);
    if (dby_syscall6(149, identity, identity, identity, 0, 0, 0) < 0)
        dby_syscall6(93, 121, 0, 0, 0, 0, 0);
    if (dby_syscall6(147, identity, identity, identity, 0, 0, 0) < 0)
        dby_syscall6(93, 122, 0, 0, 0, 0, 0);
    if (dby_syscall6(174, 0, 0, 0, 0, 0, 0) != identity ||
        dby_syscall6(176, 0, 0, 0, 0, 0, 0) != identity)
        dby_syscall6(93, 124, 0, 0, 0, 0, 0);
    char executable[] = "/system/bin/samgr";
    char diagnostic[] = "/samgr-ready-probe";
    char saMain[] = "/system/bin/sa_main";
    char profile[] = "/system/profile/multimodalinput.json";
    char *program = input ? saMain : (argc == 2 ? diagnostic : executable);
    char *arguments[] = {program, input ? profile : nullptr, nullptr};
    dby_syscall6(221, reinterpret_cast<long>(program),
                 reinterpret_cast<long>(arguments), reinterpret_cast<long>(env), 0, 0, 0);
    dby_syscall6(93, 123, 0, 0, 0, 0, 0);
    __builtin_trap();
}
