/* Probe /dev/graphics/fb0: is it a usable framebuffer we can write to? */
#define AT_FDCWD (-100)
#define O_RDWR 2

static long syscall4(long number, long a1, long a2, long a3, long a4)
{
    register long x8 __asm__("x8") = number;
    register long x0 __asm__("x0") = a1;
    register long x1 __asm__("x1") = a2;
    register long x2 __asm__("x2") = a3;
    register long x3 __asm__("x3") = a4;
    __asm__ volatile("svc #0" : "+r"(x0) : "r"(x8), "r"(x1), "r"(x2), "r"(x3) : "memory");
    return x0;
}

static long syscall6(long number, long a1, long a2, long a3, long a4, long a5, long a6)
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

static unsigned long slen(const char *text)
{
    unsigned long n = 0;
    while (text[n]) ++n;
    return n;
}

static void puts_line(const char *text)
{
    syscall4(64, 1, (long)text, (long)slen(text), 0);
}

static void puthex(const char *label, long value)
{
    char buffer[80];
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
    syscall4(64, 1, (long)buffer, (long)used, 0);
}

struct fb_bitfield { unsigned int offset, length, msb_right; };
struct fb_var_screeninfo {
    unsigned int xres, yres, xres_virtual, yres_virtual;
    unsigned int xoffset, yoffset, bits_per_pixel, grayscale;
    struct fb_bitfield red, green, blue, transp;
    unsigned int nonstd, activate, height, width, accel_flags;
    unsigned int pixclock, left_margin, right_margin, upper_margin, lower_margin;
    unsigned int hsync_len, vsync_len, sync, vmode, rotate, colorspace;
    unsigned int reserved[4];
};

struct fb_fix_screeninfo {
    char id[16];
    unsigned long smem_start;
    unsigned int smem_len;
    unsigned int type, type_aux, visual;
    unsigned short xpanstep, ypanstep, ywrapstep;
    unsigned int line_length;
    unsigned long mmio_start;
    unsigned int mmio_len, accel;
    unsigned short capabilities;
    unsigned short reserved[2];
};

#define FBIOGET_VSCREENINFO 0x4600
#define FBIOGET_FSCREENINFO 0x4602

extern "C" void runtime_start(unsigned long *)
{
    long fd = syscall4(56, AT_FDCWD, (long)"/dev/graphics/fb0", O_RDWR, 0);
    puthex("FB_OPEN ", fd);
    if (fd < 0) {
        syscall4(93, 2, 0, 0, 0);
    }
    struct fb_var_screeninfo var;
    struct fb_fix_screeninfo fix;
    for (unsigned long i = 0; i < sizeof(var); ++i) ((char *)&var)[i] = 0;
    for (unsigned long i = 0; i < sizeof(fix); ++i) ((char *)&fix)[i] = 0;
    long rc = syscall4(29, fd, FBIOGET_VSCREENINFO, (long)&var, 0);
    puthex("FB_VAR ", rc);
    if (rc == 0) {
        puthex("FB_XRES ", var.xres);
        puthex("FB_YRES ", var.yres);
        puthex("FB_BPP ", var.bits_per_pixel);
        puthex("FB_STRIDE ", var.xres_virtual);
    }
    rc = syscall4(29, fd, FBIOGET_FSCREENINFO, (long)&fix, 0);
    puthex("FB_FIX ", rc);
    if (rc == 0) {
        puthex("FB_LINELEN ", fix.line_length);
        puthex("FB_SMEMLEN ", fix.smem_len);
    }
    unsigned long size = (unsigned long)var.yres * var.xres_virtual * 4;
    if (size == 0) size = fix.smem_len;
    if (size == 0) size = 1600UL * 2560UL * 4UL;
    unsigned char *pixels = (unsigned char *)syscall6(222, 0, (long)size, 3, 1, fd, 0);
    puthex("FB_MMAP ", (long)pixels);
    if (pixels && (long)pixels > 0) {
        for (unsigned long i = 0; i + 3 < size; i += 4) {
            pixels[i + 0] = 0xf0;
            pixels[i + 1] = 0x30;
            pixels[i + 2] = 0x30;
            pixels[i + 3] = 0xff;
        }
        puts_line("FB_FILLED\n");
    }
    puts_line("FB_PROBE_DONE\n");
    syscall4(93, 0, 0, 0, 0);
}