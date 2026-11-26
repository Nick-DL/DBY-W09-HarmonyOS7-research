/* Runs in the donor musl environment with no Binder or real DRM nodes. */
extern void *dlopen(const char *, int);
extern void *dlsym(void *, const char *);
extern char *dlerror(void);
extern int printf(const char *, ...);
extern int __libc_start_main(int (*)(int, char **), int, char **, void *, void *, void *);

static int run(int argc, char **argv)
{
    const char *library = argc > 1 ? argv[1] :
        "/vendor/lib64/libdisplay_composer_service_1.5.z.so";
    void *handle = dlopen(library, 2);
    if (!handle) {
        printf("COMPOSER_DLOPEN_FAILED %s\n", dlerror());
        return 1;
    }

    void *(*create)(void) = dlsym(handle, "DisplayComposerImplGetInstance");
    if (!create) {
        printf("COMPOSER_FACTORY_MISSING %s\n", dlerror());
        return 2;
    }

    void *composer = create();
    printf("COMPOSER_FACTORY_OBJECT %p\n", composer);
    if (!composer) {
        return 3;
    }

    /* WKI 207.0.0.109 proxy Get(..., true) calls vtable slot 0xd0. */
    void **vtable = *(void ***)composer;
    int (*get_version)(void *, unsigned *, unsigned *) = vtable[0xd0 / sizeof(void *)];
    unsigned major = 0;
    unsigned minor = 0;
    int result = get_version(composer, &major, &minor);
    printf("COMPOSER_VERSION result=%d major=%u minor=%u\n", result, major, minor);
    return result == 0 && major == 1 && minor >= 5 ? 0 : 4;
}

void runtime_start(unsigned long *stack)
{
    __libc_start_main(run, stack[0], (char **)(stack + 1), 0, 0, 0);
    __builtin_trap();
}
