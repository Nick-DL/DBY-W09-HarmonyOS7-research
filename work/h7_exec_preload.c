/* Tiny static launcher: run a program with extra environment variables.
 *
 * Needed because LD_PRELOAD / LD_LIBRARY_PATH have to be in the environment of
 * the *chrooted* H7 program, and because the runner already exports an
 * LD_LIBRARY_PATH that must be replaced (musl takes the first match).
 *
 * usage: h7_exec_preload VAR=VALUE [VAR=VALUE ...] PROGRAM [ARG ...]
 */
#define SYS_EXECVE 221
#define SYS_EXIT 94

static long raw_syscall3(long number, long a1, long a2, long a3)
{
    register long x8 __asm__("x8") = number;
    register long x0 __asm__("x0") = a1;
    register long x1 __asm__("x1") = a2;
    register long x2 __asm__("x2") = a3;
    __asm__ volatile("svc #0" : "+r"(x0) : "r"(x8), "r"(x1), "r"(x2) : "memory");
    return x0;
}

static int is_assignment(const char *argument)
{
    for (const char *p = argument; *p; ++p)
        if (*p == '=') return p != argument;
    return 0;
}

/* Does env entry `entry` define the same variable as assignment `assign`? */
static int same_variable(const char *entry, const char *assign)
{
    const char *e = entry;
    const char *a = assign;
    while (*e && *a && *e == *a) {
        ++e;
        ++a;
    }
    return *a == '=' && *e == '=';
}

void runtime_start(unsigned long *stack)
{
    long argc = (long)stack[0];
    char **argv = (char **)(stack + 1);
    char **env = argv + argc + 1;

    long first = 1;
    while (first < argc && is_assignment(argv[first])) ++first;
    if (first >= argc) raw_syscall3(SYS_EXIT, 2, 0, 0);

    char *new_env[256];
    long written = 0;
    for (long i = 0; env[i] && written < 250; ++i) {
        int replaced = 0;
        for (long k = 1; k < first; ++k) {
            if (same_variable(env[i], argv[k])) {
                replaced = 1;
                break;
            }
        }
        if (replaced) continue;
        new_env[written++] = env[i];
    }
    for (long i = 1; i < first && written < 255; ++i)
        new_env[written++] = argv[i];
    new_env[written] = 0;

    raw_syscall3(SYS_EXECVE, (long)argv[first], (long)(argv + first), (long)new_env);
    raw_syscall3(SYS_EXIT, 127, 0, 0);
}