/* Observe the donor init before it enters SystemInit. The child is PID 1 only
 * inside a new PID namespace, with the parent remaining able to trace it. */
extern long syscall(long, ...);
extern int printf(const char *, ...);
extern int fflush(void *);
extern int snprintf(char *, unsigned long, const char *, ...);
extern int __libc_start_main(int (*)(int, char **), int, char **, void *, void *, void *);

struct registers {
    unsigned long x[31], sp, pc, pstate;
};
struct iovec {
    void *base;
    unsigned long len;
};

static void report_mapping(long child, unsigned long pc)
{
    char path[48], bytes[4096];
    snprintf(path, sizeof(path), "/proc/%ld/maps", child);
    const long fd = syscall(56, -100, path, 0, 0);
    if (fd < 0)
        return;
    printf("INIT_MAPS for pc=%lx\n", pc);
    fflush(0);
    long n;
    while ((n = syscall(63, fd, bytes, sizeof(bytes))) > 0) {
        if (syscall(64, 1, bytes, n) != n)
            break;
    }
    syscall(57, fd);
}

static int run(int argc, char **argv)
{
    if (argc != 4)
        return 2;
    const long child = syscall(220, 0x20000011UL, 0, 0, 0, 0);
    if (child < 0)
        return 3;
    if (child == 0) {
        if (syscall(117, 0, 0, 0, 0) < 0)
            syscall(94, 126);
        syscall(221, argv[1], argv + 1, argv + argc + 1);
        syscall(94, 127);
    }

    int status = 0;
    if (syscall(260, child, &status, 0, 0) != child)
        return 4;
    if (status != 0x57f) {
        printf("INIT_EXEC_WAIT status=%x\n", status);
        return 5;
    }
    if (syscall(117, 0x4200, child, 0, 0x100000) < 0)
        return 6;
    struct registers regs;
    struct iovec iov = {&regs, sizeof(regs)};
    int result = 8;
    int signal = 0;
    for (unsigned stop = 0; stop < 16; ++stop) {
        if (syscall(117, 7, child, 0, signal) < 0 ||
            syscall(260, child, &status, 0, 0) != child)
            break;
        if ((status & 255) != 127 || syscall(117, 0x4204, child, 1, &iov) < 0) {
            printf("INIT_RUN_WAIT status=%x\n", status);
            break;
        }
        signal = (status >> 8) & 255;
        if (signal == 5) {
            printf("INIT_STOP pc=%lx overlay=%u initial_stage=%u\n",
                   regs.pc, (unsigned)regs.x[0], (unsigned)regs.x[21]);
            report_mapping(child, regs.pc);
            result = 0;
            break;
        }
        printf("INIT_SIGNAL signal=%d pc=%lx lr=%lx\n", signal, regs.pc, regs.x[30]);
        if (signal != 4) {
            report_mapping(child, regs.pc);
            break;
        }
        // The original crypto capability check handles SIGILL itself.
        // Deliver it unchanged, so init can take its documented fallback.
    }
    fflush(0);
    if ((status & 255) == 127) {
        syscall(129, child, 9);
        syscall(260, child, &status, 0, 0);
    }
    return result;
}

void runtime_start(unsigned long *stack)
{
    __libc_start_main(run, stack[0], (char **)(stack + 1), 0, 0, 0);
    __builtin_trap();
}
