/* Probe the H7 RenderService client's direct screen-connection API. */
extern "C" void *dlopen(const char *, int);
extern "C" void *dlsym(void *, const char *);
extern "C" char *dlerror(void);
extern "C" int printf(const char *, ...);
extern "C" int fflush(void *);
extern "C" int __libc_start_main(int (*)(int, char **), int, char **,
                                 void *, void *, void *);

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
    void *library = dlopen("/lib64/librender_service_client.z.so", 2);
    if (library == nullptr) {
        printf("CONNECT_DLOPEN_FAILED %s\n", dlerror());
        return 1;
    }
    void *(*getInstance)(void) = (void *(*)(void))dlsym(
        library, "_ZN4OHOS5Rosen12RSInterfaces11GetInstanceEv");
    unsigned long (*getDefault)(void *) = (unsigned long (*)(void *))dlsym(
        library, "_ZN4OHOS5Rosen12RSInterfaces18GetDefaultScreenIdEv");
    void *getConnect = dlsym(
        library, "_ZN4OHOS5Rosen12RSInterfaces23GetConnectToRenderTokenEm");
    if (getInstance == nullptr || getDefault == nullptr || getConnect == nullptr) {
        printf("CONNECT_SYMBOL_FAILED %s\n", dlerror());
        return 2;
    }
    void *interfaces = getInstance();
    unsigned long screenId = getDefault(interfaces);
    printf("CONNECT screenId=%lu interfaces=%p\n", screenId, interfaces);
    fflush(nullptr);
    unsigned long token[4] = {};
    CallSret(interfaces, screenId, token, getConnect);
    printf("CONNECT token=%p %p %p %p\n",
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
