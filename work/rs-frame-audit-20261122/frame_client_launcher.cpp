extern "C" int printf(const char *, ...);
extern "C" int fflush(void *);
extern "C" int setenv(const char *, const char *, int);
extern "C" int execv(const char *, char *const *);
extern "C" int __libc_start_main(int (*)(int, char **), int, char **, void *, void *, void *);
static int run(int argc, char **argv)
{
    if (argc < 2) return 2;
    if (setenv("LD_PRELOAD", "/lib64/libh7_buffer_local_policy.so:/lib64/libh7_egl_forward_trace.so:/lib64/libh7_exit_request_trace.so:/lib64/libh7_event_dispatch_trace.so:/lib64/libh7_frame_client_trace.so", 1)) return 3;
    printf("LOCAL_BUFFER_LAUNCH target=%s\n", argv[1]);
    fflush(nullptr);
    execv(argv[1], argv+1);
    return 4;
}
extern "C" void runtime_start(unsigned long *stack)
{
    __libc_start_main(run, stack[0], (char **)(stack+1), nullptr, nullptr, nullptr);
    __builtin_trap();
}
