/*
 * render_launcher.c — 可选 fallback：当 LD_PRELOAD 对 render_service 无效时，
 * 用它替换 /system/bin/render_service（overlay upper），原二进制保留为
 * /system/bin/render_service.real，由本 launcher 设置 LD_PRELOAD 后 exec。
 *
 * 何时需要：
 *  - render_service 被改成静态链接（LD_PRELOAD 永远无效）；或
 *  - 被加 setuid / file capabilities（AT_SECURE 使 musl/ld.so 忽略 LD_PRELOAD）。
 * 正常情况下（H7 供体 render_service：PIE 动态、0755、无 file caps）不需要它。
 *
 * 注意（SELinux）：H7 init 在 fork 后、exec 前对 render_service 设置
 *   secon = u:r:render_service:s0；overlay upper(tmpfs) 里的 launcher 文件标签可能
 *   不被该域允许执行。若 exec 报 EACCES/EPERM，需在 preinit 里给 overlay 文件设置
 *   与 /system/bin/render_service 相同的 SELinux 标签（见 README §注入方式 C）。
 *
 * 构建：build_launcher.sh
 * 输入：无（argv/envp 全部原样透传），只追加 LD_PRELOAD。
 */
typedef long long i64;
typedef unsigned long long u64;

#define SYS_execve 221
#define SYS_exit_group 94
#define SYS_write 64
#define SYS_getpid 172

static inline i64 sys1(i64 n, i64 a)
{
    register i64 x8 asm("x8") = n;
    register i64 x0 asm("x0") = a;
    asm volatile("svc #0" : "+r"(x0) : "r"(x8) : "memory");
    return x0;
}
static inline i64 sys3(i64 n, i64 a, i64 b, i64 c)
{
    register i64 x8 asm("x8") = n;
    register i64 x0 asm("x0") = a;
    register i64 x1 asm("x1") = b;
    register i64 x2 asm("x2") = c;
    asm volatile("svc #0" : "+r"(x0) : "r"(x8), "r"(x1), "r"(x2) : "memory");
    return x0;
}

static char g_preload[] = "LD_PRELOAD=/rdtrace.so";
static char *g_envbuf[128];

void launcher_main(i64 sp)
{
    i64 *p = (i64 *)sp;
    i64 argc = *p++;
    char **argv = (char **)p;
    char **envp = (char **)(p + argc + 1); /* argc 个 argv + NULL 之后 */
    int e = 0;
    while (envp[e] && e < 126) {
        g_envbuf[e] = envp[e];
        e++;
    }
    /* 若已有 LD_PRELOAD，则把它换成我们的（简单处理：放在最后，动态链接器会合并） */
    g_envbuf[e++] = g_preload;
    g_envbuf[e] = 0;

    /* 先尝试 .real 副本（正常情况） */
    i64 r = sys3(SYS_execve, (i64)"/system/bin/render_service.real", (i64)argv, (i64)g_envbuf);
    /* 再尝试 /system/bin/render_service.orig */
    r = sys3(SYS_execve, (i64)"/system/bin/render_service.orig", (i64)argv, (i64)g_envbuf);
    /* 写一行错误并退出 */
    {
        const char *msg = "render_launcher: exec .real/.orig failed\n";
        sys3(SYS_write, 2, (i64)msg, 40);
    }
    sys1(SYS_exit_group, 127);
    for (;;) {
    }
}

__asm__(
    ".global _start\n"
    "_start:\n"
    "  mov x0, sp\n"
    "  bl launcher_main\n"
    "  mov x0, #127\n"
    "  mov x8, #94\n"
    "  svc #0\n");
