/* Dump the IDisplayComposerInterface vtable so the layer calls can be located
 * without headers: the impl lib keeps its local symbols in .gnu_debugdata.
 */
extern "C" int printf(const char *, ...);
extern "C" int fflush(void *);
extern "C" void *dlopen(const char *, int);
extern "C" void *dlsym(void *, const char *);
extern "C" char *dlerror(void);

static long syscall4(long number, long a1, long a2, long a3, long a4)
{
    register long x8 __asm__("x8") = number;
    register long x0 __asm__("x0") = a1;
    register long x1 __asm__("x1") = a2;
    register long x2 __asm__("x2") = a3;
    register long x3 __asm__("x3") = a4;
    __asm__ volatile("svc #0" : "+r"(x0) : "r"(x8), "r"(x1), "r"(x2), "r"(x3) : "memory");
    return x0;
}

static unsigned long slen(const char *text)
{
    unsigned long n = 0;
    while (text[n]) ++n;
    return n;
}

static void line(const char *text)
{
    syscall4(64, 1, (long)text, (long)slen(text), 0);
}

extern "C" void runtime_start(unsigned long *)
{
    line("CLIENT_START\n");
    void *library = dlopen("/lib64/libdisplay_composer_hdi_impl_1.5.z.so", 2);
    printf("STEP lib=%p err=%s\n", library, library ? "" : dlerror());
    fflush(nullptr);
    if (!library) {
        syscall4(93, 2, 0, 0, 0);
    }
    void *(*get)(int) = (void *(*)(int))dlsym(
        library, "_ZN4OHOS3HDI7Display8Composer4V1_525IDisplayComposerInterface3GetEb");
    printf("STEP get=%p\n", (void *)get);
    fflush(nullptr);
    if (!get) {
        syscall4(93, 3, 0, 0, 0);
    }
    void *iface = get(1);
    printf("STEP iface=%p\n", iface);
    fflush(nullptr);
    if (!iface) {
        line("IFACE_NULL\n");
        syscall4(93, 4, 0, 0, 0);
    }
    unsigned long *vtable = *(unsigned long **)iface;
    printf("STEP vtable=%p\n", (void *)vtable);
    for (int i = 0; i < 96; ++i) {
        printf("VT %d %p\n", i, (void *)vtable[i]);
    }
    fflush(nullptr);
    line("CLIENT_DONE\n");
    syscall4(93, 0, 0, 0, 0);
}