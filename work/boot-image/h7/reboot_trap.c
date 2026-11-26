/* reboot_trap.c - LD_PRELOAD interposer that logs and blocks reboot() calls
 * from H7 userspace, so we can identify who resets the device during bring-up.
 */
typedef long i64;
static inline i64 sys4(long n, i64 a, i64 b, i64 c, i64 d) {
    register i64 x8 __asm__("x8") = n;
    register i64 x0 __asm__("x0") = a;
    register i64 x1 __asm__("x1") = b;
    register i64 x2 __asm__("x2") = c;
    register i64 x3 __asm__("x3") = d;
    __asm__ volatile("svc #0" : "+r"(x0) : "r"(x8), "r"(x1), "r"(x2), "r"(x3) : "memory");
    return x0;
}
static inline i64 sys3(long n, i64 a, i64 b, i64 c) {
    register i64 x8 __asm__("x8") = n;
    register i64 x0 __asm__("x0") = a;
    register i64 x1 __asm__("x1") = b;
    register i64 x2 __asm__("x2") = c;
    __asm__ volatile("svc #0" : "+r"(x0) : "r"(x8), "r"(x1), "r"(x2) : "memory");
    return x0;
}
static inline i64 sys1(long n, i64 a) {
    register i64 x8 __asm__("x8") = n;
    register i64 x0 __asm__("x0") = a;
    __asm__ volatile("svc #0" : "+r"(x0) : "r"(x8) : "memory");
    return x0;
}
#define SYS_openat 56
#define SYS_read 63
#define SYS_write 64
#define SYS_close 57
#define SYS_gettid 178
#define AT_FDCWD (-100)

static int append(char *buf, int n, const char *s) {
    while (*s) buf[n++] = *s++;
    return n;
}
static int append_num(char *buf, int n, i64 v) {
    char t[24]; int k = 0;
    if (v < 0) { buf[n++] = '-'; v = -v; }
    if (v == 0) t[k++] = '0';
    while (v > 0) { t[k++] = (char)('0' + (v % 10)); v /= 10; }
    while (k > 0) buf[n++] = t[--k];
    return n;
}

int reboot(int cmd) {
    char buf[192];
    int n = 0;
    n = append(buf, n, "H7REBOOT reboot(");
    n = append_num(buf, n, (i64)cmd);
    n = append(buf, n, ") tid=");
    n = append_num(buf, n, sys1(SYS_gettid, 0));
    n = append(buf, n, " comm=");
    {
        char cb[64];
        int fd = (int)sys4(SYS_openat, AT_FDCWD, (i64)"/proc/self/comm", 0, 0);
        if (fd >= 0) {
            i64 r = sys3(SYS_read, fd, (i64)cb, 60);
            sys1(SYS_close, fd);
            if (r > 0) {
                int m = 0;
                while (m < r && cb[m] != '\n') { buf[n++] = cb[m++]; }
            }
        }
    }
    buf[n++] = '\n';
    int fd = (int)sys4(SYS_openat, AT_FDCWD, (i64)"/dev/kmsg", 1, 0);
    if (fd >= 0) {
        sys3(SYS_write, fd, (i64)buf, n);
        sys1(SYS_close, fd);
    }
    return -1; /* block the reboot */
}
