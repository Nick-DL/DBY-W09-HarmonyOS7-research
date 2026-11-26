extern void *dlopen(const char *, int);
extern char *dlerror(void);
extern int printf(const char *, ...);
extern int __libc_start_main(int (*)(int, char **), int, char **, void *, void *, void *);

static int run(int argc, char **argv)
{
    if (argc != 2) return 2;
    void *module = dlopen(argv[1], 2);
    if (!module) {
        printf("MMI_LOAD_FAILED %s\n", dlerror());
        return 1;
    }
    printf("MMI_LOAD_OK %s\n", argv[1]);
    return 0;
}

void runtime_start(unsigned long *stack)
{
    __libc_start_main(run, stack[0], (char **)(stack + 1), 0, 0, 0);
    __builtin_trap();
}
