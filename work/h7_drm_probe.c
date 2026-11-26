/* Minimal DRM probe for the H7 lab: can we open card0 and create a dumb buffer?
 *
 * Static aarch64, no libc: raw syscalls only. Prints one line per step so a
 * failure pinpoints the exact ioctl.
 */
#define SYS_openat 56
#define SYS_close 57
#define SYS_ioctl 29
#define SYS_write 64
#define SYS_exit 93
#define SYS_mmap 222

#define O_RDWR 2

struct drm_mode_create_dumb {
    unsigned int height;
    unsigned int width;
    unsigned int bpp;
    unsigned int flags;
    unsigned int handle;
    unsigned int pitch;
    unsigned long long size;
};

struct drm_prime_handle {
    unsigned int handle;
    unsigned int flags;
    int fd;
};

struct drm_mode_map_dumb {
    unsigned int handle;
    unsigned int pad;
    unsigned long long offset;
};

#define DRM_IOCTL_MODE_CREATE_DUMB 0xc02064b2UL
#define DRM_IOCTL_MODE_MAP_DUMB 0xc02064b3UL
#define DRM_IOCTL_MODE_DESTROY_DUMB 0xc02064b4UL
#define DRM_IOCTL_PRIME_HANDLE_TO_FD 0xc00c642dUL
#define DRM_IOCTL_SET_MASTER 0x641eUL
#define DRM_IOCTL_DROP_MASTER 0x641fUL

static long raw6(long number, long a1, long a2, long a3, long a4, long a5, long a6)
{
    register long x8 __asm__("x8") = number;
    register long x0 __asm__("x0") = a1;
    register long x1 __asm__("x1") = a2;
    register long x2 __asm__("x2") = a3;
    register long x3 __asm__("x3") = a4;
    register long x4 __asm__("x4") = a5;
    register long x5 __asm__("x5") = a6;
    __asm__ volatile("svc #0" : "+r"(x0) : "r"(x8), "r"(x1), "r"(x2), "r"(x3), "r"(x4), "r"(x5) : "memory");
    return x0;
}


static long raw(long number, long a1, long a2, long a3, long a4)
{
    register long x8 __asm__("x8") = number;
    register long x0 __asm__("x0") = a1;
    register long x1 __asm__("x1") = a2;
    register long x2 __asm__("x2") = a3;
    register long x3 __asm__("x3") = a4;
    __asm__ volatile("svc #0" : "+r"(x0) : "r"(x8), "r"(x1), "r"(x2), "r"(x3) : "memory");
    return x0;
}

static unsigned long slen(const char *text)
{
    unsigned long n = 0;
    while (text[n]) ++n;
    return n;
}

static void puts(const char *text)
{
    raw(SYS_write, 1, (long)text, (long)slen(text), 0);
}

static void puthex(const char *label, long value)
{
    char buffer[64];
    unsigned long used = 0;
    while (label[used] && used < 48) { buffer[used] = label[used]; ++used; }
    static const char digits[] = "0123456789abcdef";
    unsigned long long v = (unsigned long long)value;
    char tmp[17];
    int n = 0;
    if (v == 0) tmp[n++] = '0';
    while (v && n < 16) { tmp[n++] = digits[v & 0xf]; v >>= 4; }
    buffer[used++] = '0';
    buffer[used++] = 'x';
    while (n > 0) buffer[used++] = tmp[--n];
    buffer[used++] = '\n';
    raw(SYS_write, 1, (long)buffer, (long)used, 0);
}

void runtime_start(unsigned long *stack)
{
    (void)stack;
    long fd = raw(SYS_openat, -100 /*AT_FDCWD*/, (long)"/dev/dri/card0", O_RDWR, 0);
    puthex("DRM_OPEN ", fd);
    if (fd < 0) {
        long ion = raw(SYS_openat, -100, (long)"/dev/ion", O_RDWR, 0);
        puthex("ION_OPEN ", ion);
        raw(SYS_exit, 3, 0, 0, 0);
    }

    long master = raw(SYS_ioctl, fd, DRM_IOCTL_SET_MASTER, 0, 0);
    puthex("SET_MASTER ", master);
    if (master == 0) {
        long resources = raw(SYS_ioctl, fd, 0xc05064a0UL /*GETRESOURCES*/, 0, 0);
        puthex("GETRESOURCES(no buf) ", resources);
        raw(SYS_ioctl, fd, DRM_IOCTL_DROP_MASTER, 0, 0);
        puts("DROP_MASTER done\n");
    }

    struct drm_mode_create_dumb create;
    for (unsigned long i = 0; i < sizeof(create); ++i) ((char *)&create)[i] = 0;
    create.width = 1600;
    create.height = 2560;
    create.bpp = 32;
    long rc = raw(SYS_ioctl, fd, DRM_IOCTL_MODE_CREATE_DUMB, (long)&create, 0);
    puthex("DUMB_CREATE ", rc);
    puthex("DUMB_HANDLE ", create.handle);
    puthex("DUMB_PITCH ", create.pitch);
    puthex("DUMB_SIZE ", (long)create.size);
    if (rc == 0 && create.handle) {
        struct drm_mode_map_dumb map;
        for (unsigned long i = 0; i < sizeof(map); ++i) ((char *)&map)[i] = 0;
        map.handle = create.handle;
        rc = raw(SYS_ioctl, fd, DRM_IOCTL_MODE_MAP_DUMB, (long)&map, 0);
        puthex("DUMB_MAP ", rc);
        puthex("DUMB_OFFSET ", (long)map.offset);
        struct drm_prime_handle prime;
        for (unsigned long i = 0; i < sizeof(prime); ++i) ((char *)&prime)[i] = 0;
        prime.handle = create.handle;
        prime.fd = -1;
        long prc = raw(SYS_ioctl, fd, DRM_IOCTL_PRIME_HANDLE_TO_FD, (long)&prime, 0);
        puthex("PRIME_TO_FD ", prc);
        puthex("PRIME_FD ", (long)prime.fd);
        if (prc == 0 && prime.fd >= 0) {
            long addr = raw6(222 /*mmap*/, 0, (long)create.size, 3, 1, prime.fd, 0);
            puthex("PRIME_MMAP ", addr);
            if (addr > 0) {
                ((volatile unsigned char *)addr)[0] = 0x5a;
                puthex("PRIME_WRITE_OK ", ((volatile unsigned char *)addr)[0]);
            }
            raw(SYS_close, prime.fd, 0, 0, 0);
        }

        raw(SYS_ioctl, fd, DRM_IOCTL_MODE_DESTROY_DUMB, (long)&create.handle, 0);
    }
    raw(SYS_close, fd, 0, 0, 0);
    puts("DRM_PROBE_DONE\n");
    raw(SYS_exit, 0, 0, 0, 0);
}