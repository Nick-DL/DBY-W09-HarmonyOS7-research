/* LD_PRELOAD shim: print H7 dict-style hilog format strings to stderr.
 *
 * In HarmonyOS the HILOG_* macros expand to HiLogPrintDictNew(type, level,
 * line, file, ..., fmt, ...). The message text is *not* stored in the datagram:
 * only a format id is, and hilogd resolves it against the per-domain format
 * tables under /system/etc/hilog.
 * The lab has no hilogd, so a crashing/dying component leaves no readable text.
 *
 * This shim intercepts HiLogPrintDictNew and prints the format string that the
 * component passed (x3 = file, x6 = fmt in the shipped ABI), then returns
 * success without forwarding. Only the format text is lost-free; the values are
 * still recoverable later via the fixed args if needed.
 *
 * Build: work/build_hilog_dicttrace.sh   Use: LD_PRELOAD=.../libhilog_dicttrace.so
 */
extern long write(int, const void *, unsigned long);
extern unsigned long strlen(const char *);

static void emit(const char *prefix, const char *text)
{
    if (!text) text = "(null)";
    write(2, prefix, strlen(prefix));
    write(2, text, strlen(text));
    write(2, "\n", 1);
}

__attribute__((constructor)) static void dicttrace_loaded(void)
{
    emit("DICTTRACE ", "loaded");
}

/* Observed call convention (see bootanimation 0x16fe0 / 0x170a0):
 *   w0 = log type, w1 = level, w2 = line | domain<<16, x3 = file name,
 *   x4 = ?, x5 = fmt offset, x6 = format string, then varargs. */
int hilog_print_dict_new(int type, int level, unsigned int line,
                         const char *file, const void *unused,
                         long format_offset, const char *format, ...)
    __asm__("HiLogPrintDictNew");

int hilog_print_dict_new(int type, int level, unsigned int line,
                         const char *file, const void *unused,
                         long format_offset, const char *format, ...)
{
    (void)type;
    (void)level;
    (void)unused;
    (void)format_offset;
    emit("H7DICT ", format);
    if (file) emit("H7DICTSRC ", file);
    (void)line;
    return 0;
}

int hilog_print_comm(int type, int level, unsigned int line, const char *file,
                     const void *unused, long format_offset,
                     const char *format, ...)
    __asm__("HiLogPrintComm");

int hilog_print_comm(int type, int level, unsigned int line, const char *file,
                     const void *unused, long format_offset,
                     const char *format, ...)
{
    (void)type;
    (void)level;
    (void)unused;
    (void)format_offset;
    emit("H7COMM ", format);
    if (file) emit("H7COMMSRC ", file);
    (void)line;
    return 0;
}