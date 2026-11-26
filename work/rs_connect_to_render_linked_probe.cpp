/* Link-time H7 client probe for the RenderService screen connection token. */
extern "C" int printf(const char *, ...);
extern "C" int fflush(void *);
extern "C" int __libc_start_main(int (*)(int, char **), int, char **,
                                 void *, void *, void *);

extern "C" void *RsGetInstance()
    asm("_ZN4OHOS5Rosen12RSInterfaces11GetInstanceEv");
extern "C" unsigned long RsGetDefaultScreenId(void *)
    asm("_ZN4OHOS5Rosen12RSInterfaces18GetDefaultScreenIdEv");
extern "C" unsigned long RsGetActiveScreenId(void *)
    asm("_ZN4OHOS5Rosen12RSInterfaces17GetActiveScreenIdEv");
extern "C" unsigned long RsGetMainScreenId(void *)
    asm("_ZN4OHOS5Rosen12RSInterfaces15GetMainScreenIdEv");
extern "C" void RsGetConnectToken()
    asm("_ZN4OHOS5Rosen12RSInterfaces23GetConnectToRenderTokenEm");
extern "C" void RsGetAllScreenIds()
    asm("_ZN4OHOS5Rosen12RSInterfaces15GetAllScreenIdsEv");
extern "C" void RsGetScreenActiveMode()
    asm("_ZN4OHOS5Rosen12RSInterfaces19GetScreenActiveModeEm");

extern "C" void CallSret(void *self, unsigned long screenId, void *out,
                         void *function);
asm(".global CallSret\n"
    ".type CallSret,%function\n"
    "CallSret:\n"
    "  mov x8, x2\n"
    "  br x3\n");

static int Run(int argc, char **argv)
{
    (void)argc;
    (void)argv;
    void *interfaces = RsGetInstance();
    unsigned long screenId = RsGetDefaultScreenId(interfaces);
    unsigned long activeId = RsGetActiveScreenId(interfaces);
    unsigned long mainId = RsGetMainScreenId(interfaces);
    printf("CONNECT screenId=%lu active=%lu main=%lu interfaces=%p\n",
           screenId, activeId, mainId, interfaces);
    fflush(nullptr);
    unsigned long ids[4] = {};
    CallSret(interfaces, 0, ids, reinterpret_cast<void *>(&RsGetAllScreenIds));
    printf("SCREEN_IDS begin=%p end=%p cap=%p extra=%p\n",
           (void *)ids[0], (void *)ids[1], (void *)ids[2], (void *)ids[3]);
    fflush(nullptr);
    unsigned long mode[4] = {};
    CallSret(interfaces, 0, mode,
             reinterpret_cast<void *>(&RsGetScreenActiveMode));
    printf("MODE0 %lx %lx %lx %lx\n", mode[0], mode[1], mode[2], mode[3]);
    fflush(nullptr);
    unsigned long token[4] = {};
    const unsigned long connectScreenId =
        screenId == static_cast<unsigned long>(-1) ? 0 : screenId;
    CallSret(interfaces, connectScreenId, token,
             reinterpret_cast<void *>(&RsGetConnectToken));
    printf("CONNECT screen=%lu token=%p %p %p %p\n", connectScreenId,
           (void *)token[0], (void *)token[1], (void *)token[2],
           (void *)token[3]);
    fflush(nullptr);
    return token[0] != 0 ? 0 : 3;
}

extern "C" void runtime_start(unsigned long *stack)
{
    __libc_start_main(Run, stack[0], (char **)(stack + 1), 0, 0, 0);
    __builtin_trap();
}
