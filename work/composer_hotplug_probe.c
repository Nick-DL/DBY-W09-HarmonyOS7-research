extern void *dlopen(const char *, int);
extern void *dlsym(void *, const char *);
extern char *dlerror(void);
extern int printf(const char *, ...);
extern int __libc_start_main(int (*)(int, char **), int, char **, void *, void *, void *);

struct hotplug_result {
    unsigned count;
    unsigned display;
    _Bool connected;
};

static void on_hotplug(unsigned display, _Bool connected, void *context)
{
    struct hotplug_result *result = context;
    result->count++;
    result->display = display;
    result->connected = connected;
}

static int run(int argc, char **argv)
{
    (void)argc;
    (void)argv;
    /* Have the donor service load its VDI with the real C++ dependencies. */
    void *service = dlopen("/vendor/lib64/libdisplay_composer_service_1.5.z.so", 2);
    if (!service) {
        printf("HOTPLUG_SERVICE_FAILED %s\n", dlerror());
        return 1;
    }
    void *(*create)(void) = dlsym(service, "DisplayComposerImplGetInstance");
    if (!create || !create()) return 2;
    void *library = dlopen("/vendor/lib64/libdisplay_composer_vdi_impl.z.so", 2);
    if (!library) {
        printf("HOTPLUG_DLOPEN_FAILED %s\n", dlerror());
        return 1;
    }
    int (*register_callback)(void (*)(unsigned, _Bool, void *), void *) =
        dlsym(library, "RegHotPlugCallback");
    if (!register_callback) return 2;
    struct hotplug_result event = {0};
    int rc = register_callback(on_hotplug, &event);
    printf("DBY_HOTPLUG rc=%d calls=%u display=%u connected=%d\n",
           rc, event.count, event.display, event.connected);
    return rc == 0 && event.count == 1 && event.display == 0 && event.connected ? 0 : 3;
}

void runtime_start(unsigned long *stack)
{
    __libc_start_main(run, stack[0], (char **)(stack + 1), 0, 0, 0);
    __builtin_trap();
}
