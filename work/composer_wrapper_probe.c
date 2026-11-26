extern void *dlopen(const char *, int);
extern void *dlsym(void *, const char *);
extern char *dlerror(void);
extern int printf(const char *, ...);
extern int fflush(void *);
extern int __libc_start_main(int (*)(int, char **), int, char **, void *, void *, void *);

static int run(int argc, char **argv)
{
    (void)argc;
    void *library = dlopen(argv[1], 2);
    if (!library) {
        printf("WRAPPER_DLOPEN_FAILED %s\n", dlerror());
        return 1;
    }
    void *(*get)(int) = dlsym(library, "_ZN4OHOS3HDI7Display8Composer4V1_525IDisplayComposerInterface3GetEb");
    if (!get) {
        printf("WRAPPER_SYMBOL_FAILED %s\n", dlerror());
        return 2;
    }
    printf("WRAPPER_GET_BEGIN\n");
    fflush(0);
    /* The outer interface returns in x0. Its inner HDI Get uses x8. */
    void *result = get(1);
    printf("WRAPPER_GET_RESULT %p\n", result);
    return result ? 0 : 3;
}

void runtime_start(unsigned long *stack)
{
    __libc_start_main(run, stack[0], (char **)(stack + 1), 0, 0, 0);
    __builtin_trap();
}
