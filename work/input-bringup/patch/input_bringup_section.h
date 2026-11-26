/*
 * input_bringup_section.h  --  task-26 / I1: recovery 环境触摸输入节点补齐
 * ---------------------------------------------------------------------
 * 背景（已核实）：
 *   - DBY 触摸驱动是 **内核内建**：CONFIG_HUAWEI_THP=y / HUAWEI_TOUCH_SCREEN=y /
 *     HUAWEI_HOST_TS_KIT=y / HUAWEI_THP_{NOVATECH,GOODIX,ILITEK}=y / INPUT_EVDEV=y；
 *     /vendor/lib/modules 里没有任何触摸 .ko（只有 wifi/wigig/rmnet/lcd/perf 模块）。
 *   - recovery 启动时 THP 已经 probe 成功并注册了 evdev 设备（ds95/ds87 recovery kmsg）：
 *       "input: input_mt_wrapper as /devices/virtual/input/input2"
 *       "input: huawei,ts_pen    as /devices/virtual/input/input3"
 *   - 但 recovery initramfs **没有 ueventd、内核 DEVTMPFS 未开**，所以 /dev/input/event* 不存在，
 *     OOBE 扫描 /dev/input 得到 0 个设备（日志 `oobe touch devs = 0`）。
 *
 * 本段代码：在 preinit 里从 sysfs 枚举 /sys/class/input/eventN/dev，mknod 出
 * /dev/input/eventN（0666），并把结果写入
 *   /mnt/cache/h7-bringup/input-bringup-status.txt
 * 以及 /dev/kmsg（"IB: ..."）。没有模块可 insmod，也不需要。
 *
 * 用法（见 patch/INTEGRATION-v89.md）：
 *   1) 把本文件放到 work/boot-image/h7/input_bringup_section.h
 *   2) 在 h7_preinit_v89.c 的 helper 之后：#include "input_bringup_section.h"
 *   3) 在 fork fb_screen_child 之前调用：input_bringup_init();
 *
 * 纯 freestanding，raw syscalls，无 libc；`ib_` 前缀避免冲突。
 */
#ifndef INPUT_BRINGUP_SECTION_H
#define INPUT_BRINGUP_SECTION_H

typedef long ib_i64;

#define IB_AT_FDCWD   (-100)
#define IB_O_RDONLY   0
#define IB_O_WRONLY   1
#define IB_O_CREAT    0100
#define IB_O_TRUNC    01000
#define IB_O_APPEND   02000
#define IB_O_DIRECTORY 040000
#define IB_S_IFCHR    0020000

#define IB_SYS_read    63
#define IB_SYS_write   64
#define IB_SYS_openat  56
#define IB_SYS_close   57
#define IB_SYS_mkdirat 34
#define IB_SYS_mknodat 33
#define IB_SYS_unlinkat 35
#define IB_SYS_mount   40
#define IB_SYS_fsync   82

static inline ib_i64 ib_sys6(long n, ib_i64 a, ib_i64 b, ib_i64 c,
                             ib_i64 d, ib_i64 e, ib_i64 f)
{
    register ib_i64 x8 asm("x8") = n;
    register ib_i64 x0 asm("x0") = a;
    register ib_i64 x1 asm("x1") = b;
    register ib_i64 x2 asm("x2") = c;
    register ib_i64 x3 asm("x3") = d;
    register ib_i64 x4 asm("x4") = e;
    register ib_i64 x5 asm("x5") = f;
    asm volatile("svc #0" : "+r"(x0)
                 : "r"(x8), "r"(x1), "r"(x2), "r"(x3), "r"(x4), "r"(x5)
                 : "memory");
    return x0;
}
static inline ib_i64 ib_s1(long n, ib_i64 a) { return ib_sys6(n, a, 0, 0, 0, 0, 0); }
static inline ib_i64 ib_s3(long n, ib_i64 a, ib_i64 b, ib_i64 c)
{ return ib_sys6(n, a, b, c, 0, 0, 0); }
static inline ib_i64 ib_s4(long n, ib_i64 a, ib_i64 b, ib_i64 c, ib_i64 d)
{ return ib_sys6(n, a, b, c, d, 0, 0); }

static ib_i64 ib_slen(const char *s) { ib_i64 n = 0; while (s[n]) n++; return n; }
static void ib_puts_fd(int fd, const char *s) { if (fd >= 0) ib_s3(IB_SYS_write, fd, (ib_i64)s, ib_slen(s)); }
static void ib_puti_fd(int fd, ib_i64 v)
{
    char t[24]; int n = 0; int neg = v < 0;
    unsigned long u = neg ? (unsigned long)(-v) : (unsigned long)v;
    if (u == 0) t[n++] = '0';
    while (u > 0) { t[n++] = (char)('0' + u % 10); u /= 10; }
    if (neg) t[n++] = '-';
    { char o[24]; int i; for (i = 0; i < n; i++) o[i] = t[n - 1 - i];
      if (fd >= 0) ib_s3(IB_SYS_write, fd, (ib_i64)o, n); }
}
static void ib_hex_fd(int fd, unsigned long v)
{
    const char *hx = "0123456789abcdef";
    char t[24]; int n = 0;
    if (v == 0) t[n++] = '0';
    while (v > 0) { t[n++] = hx[v & 0xf]; v >>= 4; }
    ib_puts_fd(fd, "0x");
    { char o[24]; int i; for (i = 0; i < n; i++) o[i] = t[n - 1 - i];
      if (fd >= 0) ib_s3(IB_SYS_write, fd, (ib_i64)o, n); }
}

static int ib_open_rd(const char *p)
{
    return (int)ib_s4(IB_SYS_openat, IB_AT_FDCWD, (ib_i64)p, IB_O_RDONLY, 0);
}
static int ib_open_wr(const char *p)
{
    return (int)ib_s4(IB_SYS_openat, IB_AT_FDCWD, (ib_i64)p,
                      IB_O_WRONLY | IB_O_CREAT | IB_O_TRUNC, 0644);
}
static int ib_open_ap(const char *p)
{
    return (int)ib_s4(IB_SYS_openat, IB_AT_FDCWD, (ib_i64)p,
                      IB_O_WRONLY | IB_O_CREAT | IB_O_APPEND, 0644);
}
static ib_i64 ib_read_file(const char *p, char *buf, ib_i64 cap)
{
    int fd = ib_open_rd(p);
    ib_i64 n;
    if (fd < 0) return -1;
    n = ib_s3(IB_SYS_read, fd, (ib_i64)buf, cap - 1);
    ib_s1(IB_SYS_close, fd);
    if (n < 0) return n;
    buf[n] = 0;
    return n;
}

/* build strings without libc */
static void ib_cat(char *d, const char *s, ib_i64 cap)
{
    ib_i64 dl = ib_slen(d), i = 0;
    while (s[i] && dl + i < cap - 1) { d[dl + i] = s[i]; i++; }
    d[dl + i] = 0;
}
static void ib_copy(char *d, const char *s, ib_i64 cap)
{
    ib_i64 i = 0;
    if (cap <= 0) return;
    while (s[i] && i < cap - 1) { d[i] = s[i]; i++; }
    d[i] = 0;
}
static void ib_path_event_dev(char *dst, int idx, const char *suffix, ib_i64 cap)
{
    char num[8]; int n = 0, i;
    if (idx <= 0) num[n++] = '0';
    else { while (idx > 0) { num[n++] = (char)('0' + idx % 10); idx /= 10; } }
    ib_copy(dst, "/sys/class/input/event", cap);
    for (i = 0; i < n; i++) { char one[2]; one[0] = num[n - 1 - i]; one[1] = 0; ib_cat(dst, one, cap); }
    ib_cat(dst, suffix, cap);
}
static void ib_path_node(char *dst, int idx, ib_i64 cap)
{
    char num[8]; int n = 0, i;
    if (idx <= 0) num[n++] = '0';
    else { while (idx > 0) { num[n++] = (char)('0' + idx % 10); idx /= 10; } }
    ib_copy(dst, "/dev/input/event", cap);
    for (i = 0; i < n; i++) { char one[2]; one[0] = num[n - 1 - i]; one[1] = 0; ib_cat(dst, one, cap); }
}

/* parse "major:minor" from eventN/dev (decimal) */
static int ib_parse_dev(const char *s, int *maj, int *min)
{
    int m = 0, n = 0, seen = 0, any = 0;
    while (*s) {
        if (*s == ':') { seen = 1; s++; continue; }
        if (*s < '0' || *s > '9') break;
        if (!seen) { m = m * 10 + (*s - '0'); any = 1; }
        else { n = n * 10 + (*s - '0'); any = 1; }
        s++;
    }
    if (!seen || !any) return -1;
    *maj = m; *min = n;
    return 0;
}

/* status sink: /mnt/cache/h7-bringup/input-bringup-status.txt + /dev/kmsg */
static int ib_status_fd = -1;
static int ib_kmsg_fd = -1;
static void ib_status_open(void)
{
    if (ib_status_fd < 0)
        ib_status_fd = ib_open_ap("/mnt/cache/h7-bringup/input-bringup-status.txt");
    if (ib_kmsg_fd < 0)
        ib_kmsg_fd = (int)ib_s4(IB_SYS_openat, IB_AT_FDCWD, (ib_i64)"/dev/kmsg",
                                IB_O_WRONLY | IB_O_APPEND, 0);
}
static void ib_status(const char *key, ib_i64 val)
{
    ib_status_open();
    if (ib_status_fd >= 0) {
        ib_puts_fd(ib_status_fd, key); ib_puts_fd(ib_status_fd, "= ");
        ib_puti_fd(ib_status_fd, val); ib_puts_fd(ib_status_fd, "\n");
        ib_s1(IB_SYS_fsync, ib_status_fd);
    }
    if (ib_kmsg_fd >= 0) {
        ib_puts_fd(ib_kmsg_fd, "IB: "); ib_puts_fd(ib_kmsg_fd, key);
        ib_puts_fd(ib_kmsg_fd, " = "); ib_puti_fd(ib_kmsg_fd, val);
        ib_puts_fd(ib_kmsg_fd, "\n");
    }
}
static void ib_status_line(int idx, int maj, int min, const char *name)
{
    ib_status_open();
    if (ib_status_fd >= 0) {
        ib_puts_fd(ib_status_fd, "event"); ib_puti_fd(ib_status_fd, idx);
        ib_puts_fd(ib_status_fd, " dev="); ib_puti_fd(ib_status_fd, maj);
        ib_puts_fd(ib_status_fd, ":"); ib_puti_fd(ib_status_fd, min);
        ib_puts_fd(ib_status_fd, " name=");
        if (name && name[0]) ib_puts_fd(ib_status_fd, name);
        else ib_puts_fd(ib_status_fd, "?");
        ib_puts_fd(ib_status_fd, "\n");
        ib_s1(IB_SYS_fsync, ib_status_fd);
    }
}

/* mkdir -p style for /dev and /dev/input */
static void ib_mkdir(const char *p) { ib_s3(IB_SYS_mkdirat, IB_AT_FDCWD, (ib_i64)p, 0755); }

static void ib_node(const char *path, int maj, int min)
{
    ib_s3(IB_SYS_unlinkat, IB_AT_FDCWD, (ib_i64)path, 0);
    ib_s4(IB_SYS_mknodat, IB_AT_FDCWD, (ib_i64)path,
          IB_S_IFCHR | 0666, (ib_i64)(((min & 0xff) | ((maj & 0xfff) << 8)) |
                                     ((ib_i64)(min & ~0xff) << 12)));
}

/* 主入口：返回创建成功的 /dev/input/eventN 数量 */
static int input_bringup_init(void)
{
    char path[96], node[48], buf[96], name[96];
    int i, made = 0;
    ib_status_open();
    ib_status("start", 1);

    /* /sys 必须可用（preinit 早期已由内核挂载；保险起见再 mount 一次） */
    {
        int fd = (int)ib_s4(IB_SYS_openat, IB_AT_FDCWD, (ib_i64)"/sys/class/input",
                            IB_O_RDONLY | IB_O_DIRECTORY, 0);
        if (fd < 0) {
            ib_sys6(IB_SYS_mount, (ib_i64)"sysfs", (ib_i64)"/sys", (ib_i64)"sysfs", 0, 0, 0);
            fd = (int)ib_s4(IB_SYS_openat, IB_AT_FDCWD, (ib_i64)"/sys/class/input",
                            IB_O_RDONLY | IB_O_DIRECTORY, 0);
        }
        if (fd >= 0) ib_s1(IB_SYS_close, fd);
        ib_status("sys_input_dir", fd >= 0 ? 1 : 0);
    }

    ib_mkdir("/dev");
    ib_mkdir("/dev/input");

    for (i = 0; i < 32; i++) {
        int maj = 0, min = 0;
        ib_i64 n;
        ib_path_event_dev(path, i, "/dev", sizeof(path));
        n = ib_read_file(path, buf, sizeof(buf));
        if (n <= 0) continue;
        if (ib_parse_dev(buf, &maj, &min) != 0) continue;
        ib_path_node(node, i, sizeof(node));
        ib_node(node, maj, min);
        name[0] = 0;
        {   /* eventN/device/name（不是所有设备都有） */
            char np[128];
            ib_path_event_dev(np, i, "/device/name", sizeof(np));
            if (ib_read_file(np, name, sizeof(name)) > 0) {
                ib_i64 k = 0;
                while (name[k] && name[k] != '\n' && k < (ib_i64)sizeof(name) - 1) k++;
                name[k] = 0;
            }
        }
        made++;
        ib_status_line(i, maj, min, name);
    }

    /* 兜底：若 sysfs 读取全部失败，用 evdev 固定分配规则 mknod 13:64..13:69 */
    if (made == 0) {
        ib_status("fallback_hardcoded", 1);
        for (i = 0; i < 6; i++) {
            ib_path_node(node, i, sizeof(node));
            ib_node(node, 13, 64 + i);
            made++;
        }
    }
    ib_status("event_nodes", made);
    return made;
}

#endif /* INPUT_BRINGUP_SECTION_H */
