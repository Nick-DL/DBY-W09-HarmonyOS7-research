/* Trace only a child started by this diagnostic program. */
extern long syscall(long, ...);
extern int printf(const char *, ...);
extern int fflush(void *);
extern char *strstr(const char *, const char *);
extern int snprintf(char *, unsigned long, const char *, ...);
extern int __libc_start_main(int (*)(int, char **), int, char **, void *, void *, void *);

struct registers { unsigned long x[31], sp, pc, pstate; };
struct iovec { void *base; unsigned long length; };

static int hex_digit(char value)
{
    if (value >= '0' && value <= '9') return value - '0';
    if (value >= 'a' && value <= 'f') return value - 'a' + 10;
    if (value >= 'A' && value <= 'F') return value - 'A' + 10;
    return -1;
}

static unsigned long breakpoint_original(char **env)
{
    static const char name[] = "H7_BP_ORIGINAL=";
    for (; env && *env; ++env) {
        const char *value = *env;
        unsigned index = 0;
        while (name[index] && value[index] == name[index]) ++index;
        if (name[index]) continue;
        value += index;
        unsigned long result = 0;
        int digit;
        while ((digit = hex_digit(*value++)) >= 0) result = (result << 4) | digit;
        return result;
    }
    return 0;
}

static int environment_enabled(char **env, const char *name)
{
    for (; env && *env; ++env) {
        unsigned index = 0;
        while (name[index] && (*env)[index] == name[index]) ++index;
        if (!name[index]) return 1;
    }
    return 0;
}

static unsigned long environment_decimal(char **env, const char *name)
{
    unsigned long result = 0;
    for (; env && *env; ++env) {
        unsigned index = 0;
        while (name[index] && (*env)[index] == name[index]) ++index;
        if (name[index]) continue;
        const char *value = *env + index;
        while (*value >= '0' && *value <= '9')
            result = result * 10 + (unsigned long)(*value++ - '0');
        return result;
    }
    return 0;
}

static int replace_instruction(long child, unsigned long address, unsigned long instruction)
{
    unsigned long pair = 0;
    struct iovec local = { &pair, sizeof(pair) };
    struct iovec remote = { (void *)address, sizeof(pair) };
    long word = syscall(270, child, &local, 1, &remote, 1, 0) == sizeof(pair)
        ? (long)pair
        : syscall(117, 1, child, (void *)address, 0, 0);
    printf("TRACE instruction address=%lx before=%lx replacement=%lx\n",
           address, (unsigned long)word, instruction);
    word = (word & ~0xffffffffUL) | (instruction & 0xffffffffUL);
    int result = syscall(117, 4, child, (void *)address, word, 0) < 0 ? -1 : 0;
    pair = 0;
    long after = syscall(270, child, &local, 1, &remote, 1, 0) == sizeof(pair)
        ? (long)pair
        : syscall(117, 1, child, (void *)address, 0, 0);
    printf("TRACE instruction after=%lx result=%d\n", (unsigned long)after, result);
    return result;
}

static void report_binder_reply(long child, unsigned long address)
{
    unsigned long exchange[6];
    struct iovec local = { exchange, sizeof(exchange) };
    struct iovec remote = { (void *)address, sizeof(exchange) };
    if (syscall(270, child, &local, 1, &remote, 1, 0) != sizeof(exchange) || exchange[4] < 4)
        return;
    unsigned int command = 0;
    local = (struct iovec){ &command, sizeof(command) };
    remote = (struct iovec){ (void *)exchange[5], sizeof(command) };
    if (syscall(270, child, &local, 1, &remote, 1, 0) == sizeof(command)) {
        printf("BINDER_REPLY first=%08x bytes=%lu\n", command, exchange[4]);
        if (command == 0x720c && exchange[4] >= 8) {
            remote.base = (void *)(exchange[5] + 4);
            if (syscall(270, child, &local, 1, &remote, 1, 0) == sizeof(command))
                printf("BINDER_REPLY after_noop=%08x\n", command);
        }
        fflush(0);
    }
}

static void report_binder_transaction(long child, unsigned long address)
{
    unsigned long io[6] = {};
    struct iovec local = { io, sizeof(io) };
    struct iovec remote = { (void *)address, sizeof(io) };
    if (syscall(270, child, &local, 1, &remote, 1, 0) != sizeof(io) ||
            io[0] < 16 || !io[2]) return;
    unsigned int words[8] = {};
    local = (struct iovec){ words, sizeof(words) };
    remote = (struct iovec){ (void *)io[2], sizeof(words) };
    if (syscall(270, child, &local, 1, &remote, 1, 0) != sizeof(words)) return;
    if (words[0] != 0x40406300 && words[0] != 0x40406301) return;
    printf("BINDER_WRITE command=%08x handle=%u code=%u\n",
           words[0], words[2], words[3]);
    printf("BINDER_WRITE_RAW %08x %08x %08x %08x %08x %08x %08x %08x\n",
           words[0], words[1], words[2], words[3],
           words[4], words[5], words[6], words[7]);
    fflush(0);
}

static void report_caller(long child, const struct registers *regs, const char *label)
{
    printf("%s_CALLER pc=%lx lr=%lx fp=%lx\n", label, regs->pc, regs->x[30], regs->x[29]);
    unsigned long frame = regs->x[29];
    for (unsigned depth = 0; frame && depth < 12; ++depth) {
        unsigned long words[2];
        struct iovec local = { words, sizeof(words) };
        struct iovec remote = { (void *)frame, sizeof(words) };
        if (syscall(270, child, &local, 1, &remote, 1, 0) != sizeof(words)) break;
        printf("%s_FRAME depth=%u lr=%lx\n", label, depth, words[1]);
        if (words[0] <= frame || words[0] - frame > 1024 * 1024) break;
        frame = words[0];
    }
    char path[64], buffer[4096];
    snprintf(path, sizeof(path), "/proc/%ld/maps", child);
    long fd = syscall(56, -100, path, 0, 0);
    if (fd < 0) return;
    fflush(0);
    long count;
    while ((count = syscall(63, fd, buffer, sizeof(buffer))) > 0) {
        if (syscall(64, 1, buffer, count) != count) break;
    }
    syscall(57, fd);
}

static int trace_multithreaded(long child, unsigned long original)
{
    if (syscall(117, 7, child, 0, 0) < 0) return 2;
    for (;;) {
        int status = 0;
        long traced = syscall(260, -1, &status, 0x40000000UL, 0, 0);
        if (traced < 0) return 0;
        if ((status & 0xff) != 0x7f) {
            printf("TRACE mt exit tid=%ld status=%x\n", traced, status);
            fflush(0);
            continue;
        }
        int signal = (status >> 8) & 0xff;
        int event = (status >> 16) & 0xff;
        if (event == 1 || event == 2 || event == 3) {
            unsigned long new_tid = 0;
            if (syscall(117, 0x4201, traced, 0, &new_tid) == 0 && new_tid)
                syscall(117, 7, new_tid, 0, 0);
            syscall(117, 7, traced, 0, 0);
            continue;
        }
        if (signal != 5) {
            /* Continue newly attached threads and unrelated stop signals. */
            syscall(117, 7, traced, 0, 0);
            continue;
        }
        struct registers regs;
        struct iovec iov = { &regs, sizeof(regs) };
        if (syscall(117, 0x4204, traced, 1, &iov) < 0) return 2;
        unsigned long instruction_pair = 0;
        struct iovec instruction_local = { &instruction_pair, sizeof(instruction_pair) };
        struct iovec instruction_remote = { (void *)regs.pc, sizeof(instruction_pair) };
        if (syscall(270, traced, &instruction_local, 1, &instruction_remote, 1, 0)
                == sizeof(instruction_pair) &&
            (instruction_pair & 0xffffffffUL) != 0xd4200000UL) {
            syscall(117, 7, traced, 0, 0);
            continue;
        }
        printf("TRACE mt breakpoint tid=%ld pc=%lx w0=%d x1=%lx x2=%lx x8=%lx x9=%lx sp=%lx\n",
               traced, regs.pc, (int)regs.x[0], regs.x[1], regs.x[2],
               regs.x[8], regs.x[9], regs.sp);
        unsigned long field = 0;
        struct iovec local = { &field, sizeof(field) };
        const unsigned long offsets[] = {0x10, 0x18, 0x20, 0x28, 0x30, 0x48, 0x58};
        for (unsigned i = 0; i < sizeof(offsets) / sizeof(offsets[0]); ++i) {
            struct iovec remote = { (void *)(regs.sp + offsets[i]), sizeof(field) };
            if (syscall(270, traced, &local, 1, &remote, 1, 0) == sizeof(field))
                printf("TRACE mt sp%lx=%lx\n", offsets[i], field);
        }
        if (regs.x[0]) {
            const unsigned long object_offsets[] = {0x30, 0x48, 0x58};
            for (unsigned i = 0; i < sizeof(object_offsets) / sizeof(object_offsets[0]); ++i) {
                struct iovec remote = {
                    (void *)(regs.x[0] + object_offsets[i]), sizeof(field)
                };
                if (syscall(270, traced, &local, 1, &remote, 1, 0) == sizeof(field))
                    printf("TRACE mt x0_%lx=%lx\n", object_offsets[i], field);
            }
        }
        if (regs.x[8]) {
            const unsigned long object_offsets[] = {0x48, 0x58};
            for (unsigned i = 0; i < sizeof(object_offsets) / sizeof(object_offsets[0]); ++i) {
                struct iovec remote = {
                    (void *)(regs.x[8] + object_offsets[i]), sizeof(field)
                };
                if (syscall(270, traced, &local, 1, &remote, 1, 0) == sizeof(field))
                    printf("TRACE mt x8_%lx=%lx\n", object_offsets[i], field);
            }
        }
        if (!original || replace_instruction(traced, regs.pc, original) < 0) {
            printf("TRACE mt restore_failed\n");
            syscall(117, 7, traced, 0, 0);
            continue;
        }
        if (syscall(117, 9, traced, 0, 0, 0) < 0) return 2;
        int step_status = 0;
        if (syscall(260, traced, &step_status, 0x40000000UL, 0, 0) < 0) return 2;
        printf("TRACE mt single_step_status=%x\n", step_status);
        if (!((step_status & 0xff) == 0x7f))
            continue;
        if (replace_instruction(traced, regs.pc, 0xd4200000UL) < 0)
            printf("TRACE mt reinsert_failed\n");
        syscall(117, 7, traced, 0, 0);
        fflush(0);
    }
}

static int attach_existing_threads(long child)
{
    char path[64];
    snprintf(path, sizeof(path), "/proc/%ld/task", child);
    long fd = syscall(56, -100, path, 0x4000, 0);
    if (fd < 0) {
        printf("TRACE attach open_failed path=%s result=%ld\n", path, fd);
        return 2;
    }
    long tids[256];
    unsigned count = 0;
    char buffer[4096];
    long bytes;
    while ((bytes = syscall(61, fd, buffer, sizeof(buffer))) > 0) {
        long offset = 0;
        while (offset < bytes) {
            struct {
                unsigned long inode;
                long offset;
                unsigned short record_length;
                unsigned char type;
                char name[1];
            } *entry = (void *)(buffer + offset);
            if (!entry->record_length || offset + entry->record_length > bytes) break;
            unsigned long tid = 0;
            int digits = 0;
            for (const char *p = entry->name; *p >= '0' && *p <= '9'; ++p, ++digits)
                tid = tid * 10 + (unsigned long)(*p - '0');
            if (digits && count < sizeof(tids) / sizeof(tids[0]))
                tids[count++] = (long)tid;
            offset += entry->record_length;
        }
    }
    syscall(57, fd);
    if (!count) return 2;

    for (unsigned i = 0; i < count; ++i) {
        long tid = tids[i];
        if (syscall(117, 16, tid, 0, 0) < 0) {
            printf("TRACE attach failed tid=%ld\n", tid);
            continue;
        }
        int status = 0;
        if (syscall(260, tid, &status, 0x40000000UL, 0, 0) < 0) {
            printf("TRACE attach wait failed tid=%ld\n", tid);
            continue;
        }
        if (syscall(117, 0x4200, tid, 0, 0x10005fUL) < 0)
            printf("TRACE attach options failed tid=%ld\n", tid);
        if (tid != child) syscall(117, 7, tid, 0, 0);
    }
    printf("TRACE attach complete threads=%u main=%ld\n", count, child);
    fflush(0);
    return 0;
}

static int run(int argc, char **argv)
{
    if (argc < 2) return 2;
    unsigned long original = breakpoint_original(argv + argc + 1);
    char **environment = argv + argc + 1;
    int multithread = environment_enabled(environment, "H7_MULTITHREAD=1");
    int dump_maps = environment_enabled(environment, "H7_BP_MAPS=1");
    unsigned long attach_delay = environment_decimal(environment, "H7_ATTACH_DELAY=");
    unsigned long attach_pid = environment_decimal(environment, "H7_ATTACH_PID=");
    long child = attach_pid ? (long)attach_pid : syscall(220, 17, 0, 0, 0, 0);
    if (child < 0) return 2;
    if (!attach_pid && child == 0) {
        if (!attach_delay && syscall(117, 0, 0, 0, 0) < 0) syscall(94, 126);
        syscall(129, syscall(172), 19);
        char **env = argv + argc + 1;
        syscall(221, argv[1], argv + 1, env);
        syscall(94, 127);
    }

    int status;
    if (attach_pid || attach_delay) {
        struct { long seconds; long nanoseconds; } delay = {
            (long)attach_delay, 0
        };
        if (attach_delay && syscall(101, &delay, 0, 0, 0, 0) < 0) return 2;
        if (attach_existing_threads(child) != 0) return 2;
    } else {
        if (syscall(260, child, &status, 0, 0) < 0 || (status & 255) != 127) return 2;
        /* EXITKILL, TRACEEXIT, TRACEEXEC, TRACESYSGOOD. */
        unsigned long trace_options = multithread ? 0x10005fUL : 0x100051UL;
        if (syscall(117, 0x4200, child, 0, trace_options) < 0) {
            syscall(129, child, 9);
            return 2;
        }
    }
    if (multithread) return trace_multithreaded(child, original);
    unsigned long number = 0, fd = 0, request = 0, argument = 0;
    char path[256];
    struct unix_address { unsigned short family; char path[108]; } address;
    int entering = 1, signal = 0, resumed = 0;
    long start[2] = {0}, now[2];
    syscall(113, 1, start);
    int sampled = 0;
    for (;;) {
        if ((!resumed && syscall(117, 24, child, 0, signal) < 0) ||
            syscall(260, child, &status, 0, 0) < 0) return 2;
        resumed = 0;
        if ((status & 255) != 127) {
            printf("TRACE final wait_status=%x\n", status);
            return (status & 127) ? 128 + (status & 127) : status >> 8;
        }
        signal = (status >> 8) & 255;
        if (signal != 133) {
            if ((status >> 16) == 4) signal = 0;
            else if ((status >> 16) == 6) {
                unsigned long message = 0;
                syscall(117, 0x4201, child, 0, &message);
                printf("TRACE exit_event wait_status=%lx\n", message);
                struct registers regs;
                struct iovec iov = { &regs, sizeof(regs) };
                if (syscall(117, 0x4204, child, 1, &iov) == 0)
                    report_caller(child, &regs, "EXIT");
                signal = 0;
            }
            else if (signal == 11 || signal == 7) {
                struct registers regs;
                struct iovec iov = { &regs, sizeof(regs) };
                if (syscall(117, 0x4204, child, 1, &iov) == 0)
                    report_caller(child, &regs, "FAULT");
            }
            else if (signal == 5) {
                struct registers regs;
                struct iovec iov = { &regs, sizeof(regs) };
                if (syscall(117, 0x4204, child, 1, &iov) == 0) {
                    printf("TRACE breakpoint pc=%lx w0=%d x1=%lx x2=%lx x8=%lx x9=%lx\n",
                           regs.pc, (int)regs.x[0], regs.x[1], regs.x[2],
                           regs.x[8], regs.x[9]);
                    if (dump_maps) report_caller(child, &regs, "BREAK_MAP");
                    unsigned long field = 0;
                    struct iovec local = { &field, sizeof(field) };
                    unsigned long vtable = 0;
                    struct iovec vtable_remote = { (void *)regs.x[0], sizeof(vtable) };
                    if (regs.x[0] &&
                        syscall(270, child, &local, 1, &vtable_remote, 1, 0) == sizeof(vtable)) {
                        printf("TRACE breakpoint x0_vtable=%lx\n", vtable);
                        const unsigned long slots[] = {0x18, 0x20, 0x28, 0x30};
                        for (unsigned i = 0; i < sizeof(slots) / sizeof(slots[0]); ++i) {
                            struct iovec slot_remote = {
                                (void *)(vtable + slots[i]), sizeof(field)
                            };
                            if (syscall(270, child, &local, 1, &slot_remote, 1, 0) == sizeof(field))
                                printf("TRACE breakpoint vtable%lx=%lx\n", slots[i], field);
                        }
                    }
                    struct iovec remote = { (void *)(regs.x[0] + 0x30), sizeof(field) };
                    if (syscall(270, child, &local, 1, &remote, 1, 0) == sizeof(field))
                        printf("TRACE breakpoint field30=%lx\n", field);
                    remote.base = (void *)(regs.x[0] + 0x48);
                    if (syscall(270, child, &local, 1, &remote, 1, 0) == sizeof(field))
                        printf("TRACE breakpoint field48=%lx\n", field);
                    remote.base = (void *)(regs.x[0] + 0x58);
                    if (syscall(270, child, &local, 1, &remote, 1, 0) == sizeof(field))
                        printf("TRACE breakpoint field58=%lx\n", field);
                    remote.base = (void *)(regs.x[8] + 0x48);
                    if (syscall(270, child, &local, 1, &remote, 1, 0) == sizeof(field))
                        printf("TRACE breakpoint x8_field48=%lx\n", field);
                    remote.base = (void *)(regs.x[8] + 0x58);
                    if (syscall(270, child, &local, 1, &remote, 1, 0) == sizeof(field))
                        printf("TRACE breakpoint x8_field58=%lx\n", field);
                    remote.base = (void *)(regs.sp + 0x10);
                    if (syscall(270, child, &local, 1, &remote, 1, 0) == sizeof(field))
                        printf("TRACE breakpoint sp_field10=%lx\n", field);
                    remote.base = (void *)(regs.sp + 0x18);
                    if (syscall(270, child, &local, 1, &remote, 1, 0) == sizeof(field))
                        printf("TRACE breakpoint sp_field18=%lx\n", field);
                    remote.base = (void *)(regs.sp + 0x20);
                    if (syscall(270, child, &local, 1, &remote, 1, 0) == sizeof(field))
                        printf("TRACE breakpoint sp_field20=%lx\n", field);
                    remote.base = (void *)(regs.sp + 0x28);
                    if (syscall(270, child, &local, 1, &remote, 1, 0) == sizeof(field))
                        printf("TRACE breakpoint sp_field28=%lx\n", field);
                    if (original) {
                        printf("TRACE breakpoint restore=%lx\n", original);
                        if (replace_instruction(child, regs.pc, original) < 0) {
                            printf("TRACE breakpoint poke_original_failed\n");
                        } else if (syscall(117, 9, child, 0, 0, 0) < 0) {
                            printf("TRACE breakpoint single_step_failed\n");
                        } else {
                            int step_status = 0;
                            if (syscall(260, child, &step_status, 0, 0, 0) < 0) return 2;
                            printf("TRACE breakpoint single_step_status=%x\n", step_status);
                            struct registers step_regs;
                            struct iovec step_iov = { &step_regs, sizeof(step_regs) };
                            if (syscall(117, 0x4204, child, 1, &step_iov) == 0)
                                printf("TRACE breakpoint single_step_pc=%lx\n", step_regs.pc);
                            if ((step_status & 127) == 127) {
                                /* Observe once, then leave the original instruction in place. */
                                if (syscall(117, 7, child, 0, 0) < 0) {
                                    printf("TRACE breakpoint resume_failed\n");
                                    return 2;
                                }
                                resumed = 1;
                                fflush(0);
                                continue;
                            }
                        }
                    }
                }
                signal = 0;
                fflush(0);
            }
            continue;
        }
        signal = 0;
        struct registers regs;
        struct iovec iov = { &regs, sizeof(regs) };
        if (syscall(117, 0x4204, child, 1, &iov) < 0) return 2;
        if (entering) {
            number = regs.x[8];
            if (number == 93 || number == 94) {
                printf("EXIT_SYSCALL nr=%lu status=%lu\n", number, regs.x[0]);
                report_caller(child, &regs, "EXIT");
            }
            if (!sampled && syscall(113, 1, now) == 0 && now[0] - start[0] >= 4) {
                printf("LATE_SYSCALL nr=%lu\n", number);
                report_caller(child, &regs, "LATE");
                sampled = 1;
            }
            fd = regs.x[0];
            request = regs.x[1];
            argument = regs.x[2];
            if (number == 29 && (unsigned int)request == 0xc0306201)
                report_binder_transaction(child, argument);
            if (number == 203) {
                struct iovec local = { &address, sizeof(address) };
                struct iovec remote = { (void *)request, sizeof(address) };
                long n = syscall(270, child, &local, 1, &remote, 1, 0);
                if (n < 2 || address.family != 1) address.path[0] = 0;
                address.path[sizeof(address.path) - 1] = 0;
            } else if (number == 56) {
                struct iovec local = { path, sizeof(path) - 1 };
                struct iovec remote = { (void *)request, sizeof(path) - 1 };
                long n = syscall(270, child, &local, 1, &remote, 1, 0);
                path[n > 0 ? n : 0] = 0;
            }
        } else if (number == 203 && strstr(address.path, "paramservice")) {
            printf("TRACE connect %s result=%ld\n", address.path, (long)regs.x[0]);
            fflush(0);
        } else if (number == 56 && (strstr(path, "composer") || strstr(path, "/dev/") ||
                                  strstr(path, "graphic_config") || strstr(path, "mmi-server") ||
                                  strstr(path, "multimodalinput"))) {
            printf("TRACE open %s result=%ld\n", path, (long)regs.x[0]);
            if (strstr(path, "/dev/binder")) report_caller(child, &regs, "BINDER");
            fflush(0);
        } else if (number == 29 || number == 222 || number == 279) {
            printf("TRACE nr=%lu arg0=%lx arg1=%lx result=%ld\n", number, fd, request, (long)regs.x[0]);
            if (number == 29) fflush(0);
            if (number == 29 && (unsigned int)request == 0xc0306201 && regs.x[0] == 0)
                report_binder_reply(child, argument);
        }
        entering = !entering;
    }
}

void runtime_start(unsigned long *stack)
{
    __libc_start_main(run, stack[0], (char **)(stack + 1), 0, 0, 0);
    __builtin_trap();
}
