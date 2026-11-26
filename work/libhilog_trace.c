/* libhilog replacement for the private lab: print what components log.
 *
 * H7 components log through libhilog.so. In HarmonyOS most messages go through
 * the "dict" path (HiLogPrintDictNew): only a format id travels in the datagram
 * and hilogd resolves the text from /system/etc/hilog format tables. The lab has
 * no hilogd, so those messages show up with an empty body and we cannot see why
 * BootAnimation gives up before requesting its first frame.
 *
 * This library exports the full libhilog.so symbol set. The dict/print entry
 * points write the format string that the caller passed (observed ABI: the
 * format pointer arrives in x6, the file name in x3) straight to stderr; all
 * remaining helpers are inert stubs so that every dependent library still loads.
 *
 * Only bound over $ROOT/lib64/libhilog.so during the animation phase.
 */
extern long write(int, const void *, unsigned long);
extern unsigned long strlen(const char *);

static const char *safe_string(const void *pointer)
{
    unsigned long value = (unsigned long)pointer;
    if (value < 0x10000UL || value > 0x00007fffffffffffUL) return 0;
    return (const char *)pointer;
}

static void emit(const char *prefix, const char *text)
{
    write(2, prefix, strlen(prefix));
    if (text) write(2, text, strlen(text));
    write(2, "\n", 1);
}

/* Bounded, fault-tolerant string emission: log call sites in this build use
 * several different fixed-argument counts, so only print when the pointer looks
 * like a plausible short printable string. */
static void emit_checked(const char *prefix, const void *pointer)
{
    unsigned long value = (unsigned long)pointer;
    if (value < 0x10000UL || value > 0x00007fffffffffffUL) return;
    const char *text = (const char *)pointer;
    unsigned long length = 0;
    while (length < 512) {
        char c = text[length];
        if (c == 0) break;
        if (c < 0x20 || c > 0x7e) return;
        ++length;
    }
    if (length == 0 || length >= 512) return;
    write(2, prefix, strlen(prefix));
    write(2, text, length);
    write(2, "\n", 1);
}

static void emit_pair(const char *prefix, const char *file, const char *format)
{
    write(2, prefix, strlen(prefix));
    if (file) {
        write(2, file, strlen(file));
        write(2, ": ", 2);
    }
    if (format) write(2, format, strlen(format));
    write(2, "\n", 1);
}

/* ---- dict-path logging: x3 = file, x6 = format string ---- */
int hilog_print_dict_new(int type, int level, unsigned int line, const char *file,
                         const void *unused, long format_offset, const char *format, ...)
    __asm__("HiLogPrintDictNew");
int hilog_print_dict_new(int type, int level, unsigned int line, const char *file,
                         const void *unused, long format_offset, const char *format, ...)
{
    (void)type; (void)level; (void)line; (void)file; (void)unused; (void)format_offset;
    emit_checked("H7DICT ", format);
    return 0;
}

int hilog_print_comm(int type, int level, unsigned int line, const char *file,
                     const void *unused, long format_offset, const char *format, ...)
    __asm__("HiLogPrintComm");
int hilog_print_comm(int type, int level, unsigned int line, const char *file,
                     const void *unused, long format_offset, const char *format, ...)
{
    (void)type; (void)level; (void)line; (void)unused; (void)format_offset;
    emit_pair("H7COMM ", safe_string(file), safe_string(format));
    return 0;
}

int hilog_print_dict(int type, int level, unsigned int line, const char *file,
                     const void *unused, long format_offset, const char *format, ...)
    __asm__("HiLogPrintDict");
int hilog_print_dict(int type, int level, unsigned int line, const char *file,
                     const void *unused, long format_offset, const char *format, ...)
{
    (void)type; (void)level; (void)line; (void)unused; (void)format_offset;
    emit_pair("H7DICTD ", safe_string(file), safe_string(format));
    return 0;
}

int hilog_print_no_dict(int type, int level, unsigned int line, const char *file,
                        const void *unused, long format_offset, const char *format, ...)
    __asm__("HiLogPrintNoDict");
int hilog_print_no_dict(int type, int level, unsigned int line, const char *file,
                        const void *unused, long format_offset, const char *format, ...)
{
    (void)type; (void)level; (void)line; (void)unused; (void)format_offset;
    emit_pair("H7NODICT ", safe_string(file), safe_string(format));
    return 0;
}

/* ---- classic C API: (type, level, domain, tag, fmt, ...) ---- */
int hilog_print(int type, int level, unsigned int domain, const char *tag,
                const char *format, ...)
    __asm__("HiLogPrint");
int hilog_print(int type, int level, unsigned int domain, const char *tag,
                const char *format, ...)
{
    (void)type; (void)level; (void)domain;
    emit_pair("H7PRINT ", safe_string(tag), safe_string(format));
    return 0;
}

int hilog_print_args(int type, int level, unsigned int domain, const char *tag,
                     const char *format, void *arguments)
    __asm__("HiLogPrintArgs");
int hilog_print_args(int type, int level, unsigned int domain, const char *tag,
                     const char *format, void *arguments)
{
    (void)type; (void)level; (void)domain; (void)arguments;
    emit_pair("H7ARGS ", safe_string(tag), safe_string(format));
    return 0;
}

/* ---- C++ HiLog::Level(HiLogLabel const&, char const*, ...) ----
 * HiLogLabel layout: int type; unsigned int domain; const char *tag; */
static void emit_label(const char *prefix, const void *label, const char *format)
{
    const char *tag = 0;
    if (label) {
        const char *const *slot = (const char *const *)((const char *)label + 8);
        tag = safe_string(*slot);
    }
    emit_pair(prefix, tag, safe_string(format));
}

int hilog_cpp_debug(const void *label, const char *format, ...)
    __asm__("_ZN4OHOS9HiviewDFX5HiLog5DebugERKNS0_10HiLogLabelEPKcz");
int hilog_cpp_debug(const void *label, const char *format, ...)
{
    emit_label("H7D ", label, format);
    return 0;
}

int hilog_cpp_info(const void *label, const char *format, ...)
    __asm__("_ZN4OHOS9HiviewDFX5HiLog4InfoERKNS0_10HiLogLabelEPKcz");
int hilog_cpp_info(const void *label, const char *format, ...)
{
    emit_label("H7I ", label, format);
    return 0;
}

int hilog_cpp_warn(const void *label, const char *format, ...)
    __asm__("_ZN4OHOS9HiviewDFX5HiLog4WarnERKNS0_10HiLogLabelEPKcz");
int hilog_cpp_warn(const void *label, const char *format, ...)
{
    emit_label("H7W ", label, format);
    return 0;
}

int hilog_cpp_error(const void *label, const char *format, ...)
    __asm__("_ZN4OHOS9HiviewDFX5HiLog5ErrorERKNS0_10HiLogLabelEPKcz");
int hilog_cpp_error(const void *label, const char *format, ...)
{
    emit_label("H7E ", label, format);
    return 0;
}

int hilog_cpp_fatal(const void *label, const char *format, ...)
    __asm__("_ZN4OHOS9HiviewDFX5HiLog5FatalERKNS0_10HiLogLabelEPKcz");
int hilog_cpp_fatal(const void *label, const char *format, ...)
{
    emit_label("H7F ", label, format);
    return 0;
}

/* ---- inert helpers ---- */
int hilog_is_loggable(unsigned int domain, const char *tag, int level)
    __asm__("HiLogIsLoggable");
int hilog_is_loggable(unsigned int domain, const char *tag, int level)
{
    (void)domain; (void)tag; (void)level;
    return 1;
}

int hilog_register_get_id_fun(void *function) __asm__("HiLogRegisterGetIdFun");
int hilog_register_get_id_fun(void *function) { (void)function; return 0; }

int hilog_unregister_get_id_fun(void *function) __asm__("HiLogUnregisterGetIdFun");
int hilog_unregister_get_id_fun(void *function) { (void)function; return 0; }

int hilog_set_app_log_level(int level) __asm__("HiLogSetAppLogLevel");
int hilog_set_app_log_level(int level) { (void)level; return 0; }

int hilog_set_app_min_log_level(int level) __asm__("HiLogSetAppMinLogLevel");
int hilog_set_app_min_log_level(int level) { (void)level; return 0; }

int hilog_get_socket_fd(void) __asm__("HilogGetSocketFd");
int hilog_get_socket_fd(void) { return -1; }

int hilog_close_socket_fd(void) __asm__("HilogCloseSocketFd");
int hilog_close_socket_fd(void) { return 0; }

int hilog_get_output_type(void) __asm__("_ZN4OHOS9HiviewDFX18HiLogGetOutputTypeEv");
int hilog_get_output_type(void) { return 0; }

int hilog_get_output_dir(char *buffer, unsigned int length)
    __asm__("_ZN4OHOS9HiviewDFX17HiLogGetOutputDirEPcj");
int hilog_get_output_dir(char *buffer, unsigned int length)
{
    (void)buffer; (void)length;
    return 0;
}

int hilog_set_output_type(int type) __asm__("_ZN4OHOS9HiviewDFX18HiLogSetOutputTypeE10OutputType");
int hilog_set_output_type(int type) { (void)type; return 0; }

int hilog_set_output_type_by_domain(int type, int *domains, int count, int enable)
    __asm__("_ZN4OHOS9HiviewDFX28HiLogSetOutputTypeByDomainIdE10OutputTypePiib");
int hilog_set_output_type_by_domain(int type, int *domains, int count, int enable)
{
    (void)type; (void)domains; (void)count; (void)enable;
    return 0;
}

int hilog_clean_app_log(void) __asm__("_ZN4OHOS9HiviewDFX16HiLogCleanAppLogEv");
int hilog_clean_app_log(void) { return 0; }

int hilog_flush_app_log(void) __asm__("_ZN4OHOS9HiviewDFX16HiLogFlushAppLogEv");
int hilog_flush_app_log(void) { return 0; }

int hilog_get_app_log_file(int index, char *buffer, int length)
    __asm__("_ZN4OHOS9HiviewDFX18HiLogGetAppLogFileEiPcj");
int hilog_get_app_log_file(int index, char *buffer, int length)
{
    (void)index; (void)buffer; (void)length;
    return 0;
}

__attribute__((constructor)) static void hilog_trace_loaded(void)
{
    emit("HILOGTRACE ", "loaded");
}