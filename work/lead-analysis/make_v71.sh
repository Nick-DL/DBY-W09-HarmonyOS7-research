#!/bin/bash
# v71 = v70 + DBY VDI injection (bind-mount replacement of the two Kirin VDI .so)
#        + /dev/dri nodes + optional one-time DRM selftest (/dby-vdi/SELFTEST_ON)
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v70.c" "$H/h7_preinit_v71.c"
python3 - "$H/h7_preinit_v71.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# 1) insert VDI helpers before the logger section
anchor = '/* logger: kmsg capture + snapshots (paths on the cache fs) */'
assert anchor in s
helpers = r'''/* ===== DBY VDI injection (bind-mount replacement of Kirin display VDI) ===== */
#define VDI_DIR_A "/dby-vdi"
#define VDI_DIR_B "/mnt/data/h7-port-test-store/dby-vdi"
#define VDI_COMPOSER_NAME "libdisplay_composer_vdi_impl.z.so"
#define VDI_BUFFER_NAME "libdisplay_buffer_vdi_impl.z.so"
#define VDI_SELFTEST_NAME "dby_vdi_selftest"
#define VDI_TGT_COMPOSER "/usr/vendor/lib64/" VDI_COMPOSER_NAME
#define VDI_TGT_BUFFER "/usr/vendor/lib64/passthrough/indirect/" VDI_BUFFER_NAME
#define VDI_MS_BIND 4096

static i64 vdi_file_exists(const char *p)
{
    int fd = open_rd(p);
    if (fd >= 0) { sys1(SYS_close, fd); return 1; }
    return 0;
}
static i64 vdi_mkdir(const char *p)
{
    i64 r = sys3(SYS_mkdirat, AT_FDCWD, (i64)p, 0755);
    return (r == 0 || r == -17) ? 0 : r;
}
static i64 vdi_bind(const char *src, const char *dst, const char *tag)
{
    i64 r = sys6(SYS_mount, (i64)src, (i64)dst, 0, VDI_MS_BIND, 0, 0);
    mlog(tag, r);
    return r;
}
static i64 vdi_dri_nodes(void)
{
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/dev/dri", 0755);
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/dev/dri", 0755);
    mlog("vdi host card0", sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/dri/card0", S_IFCHR | 0666, makedev(226, 0)));
    mlog("vdi chroot card0", sys4(SYS_mknodat, AT_FDCWD, (i64)"/usr/dev/dri/card0", S_IFCHR | 0666, makedev(226, 0)));
    sys4(SYS_fchmodat, AT_FDCWD, (i64)"/dev/dri/card0", 0666, 0);
    sys4(SYS_fchmodat, AT_FDCWD, (i64)"/usr/dev/dri/card0", 0666, 0);
    if (vdi_file_exists("/dev/kgsl-3d0"))
        sys4(SYS_fchmodat, AT_FDCWD, (i64)"/dev/kgsl-3d0", 0666, 0);
    return 0;
}
static i64 vdi_inject(void)
{
    const char *dir = 0;
    if (vdi_file_exists(VDI_DIR_A "/" VDI_COMPOSER_NAME)) dir = VDI_DIR_A;
    else if (vdi_file_exists(VDI_DIR_B "/" VDI_COMPOSER_NAME)) dir = VDI_DIR_B;
    mlog("vdi asset dir found", dir ? 1 : 0);
    if (!dir) return -2;
    vdi_mkdir("/usr/vendor/lib64/passthrough/indirect");
    i64 r1 = vdi_bind(VDI_DIR_A "/" VDI_COMPOSER_NAME, VDI_TGT_COMPOSER, "vdi bind composer");
    i64 r2 = vdi_bind(VDI_DIR_A "/" VDI_BUFFER_NAME, VDI_TGT_BUFFER, "vdi bind buffer");
    mlog("vdi inject result", (r1 == 0 && r2 == 0) ? 0 : -1);
    return (r1 == 0 && r2 == 0) ? 0 : -1;
}
static i64 vdi_selftest(i64 seconds)
{
    const char *bin = VDI_DIR_A "/" VDI_SELFTEST_NAME;
    if (!vdi_file_exists(bin)) { mlog("vdi selftest missing", 1); return -1; }
    i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
    if (pid == 0) {
        char *av[3];
        char secbuf[24];
        int k = 0;
        const char *pre = "--seconds=";
        while (pre[k]) { secbuf[k] = pre[k]; k++; }
        {
            char tmp[8]; int n = 0; i64 v = seconds;
            if (v <= 0) tmp[n++] = '5';
            while (v > 0 && n < 7) { tmp[n++] = (char)('0' + (v % 10)); v /= 10; }
            while (n > 0) secbuf[k++] = tmp[--n];
        }
        secbuf[k] = 0;
        av[0] = (char *)bin; av[1] = secbuf; av[2] = 0;
        char *ev[2]; ev[0] = (char *)"PATH=/"; ev[1] = 0;
        int lf = open_wr("/mnt/cache/h7-bringup/vdi-selftest.log");
        if (lf >= 0) { sys3(24, lf, 1, 0); sys3(24, lf, 2, 0); }
        sys3(SYS_execve, (i64)av[0], (i64)av, (i64)ev);
        sys1(SYS_exit, 127);
    }
    mlog("vdi selftest pid", pid);
    i64 st = 0;
    sys4(260 /*SYS_wait4*/, pid, (i64)&st, 0, 0);
    mlog("vdi selftest status", st);
    return (st == 0) ? 0 : -1;
}
/* ===== end DBY VDI injection ===== */

''' + anchor
s = s.replace(anchor, helpers, 1)

# 2) call injection + optional selftest after the last mount (mount ulog line)
anchor2 = '    mlog("mount ulog", mount_retry("/dev/sda10", "/usr/log", "ext4", 0, 0, "mount ulog"));'
assert anchor2 in s
call = anchor2 + '''
    /* DBY VDI: replace Kirin composer/buffer VDI with our msm DRM/KMS versions */
    vdi_dri_nodes();
    mlog("vdi inject", vdi_inject());
    if (vdi_file_exists(VDI_DIR_A "/SELFTEST_ON")) {
        mlog("vdi selftest requested", 1);
        mlog("vdi selftest result", vdi_selftest(6));
    }'''
s = s.replace(anchor2, call, 1)

# 3) skip the fb log child when SELFTEST_ON (let the colour bars stay visible)
old_fb = '    /* DRM/framebuffer live-log child (draws boot progress on the panel) */'
assert old_fb in s
new_fb = '''    /* DRM/framebuffer live-log child (skipped for a one-time VDI selftest run) */
    if (!vdi_file_exists(VDI_DIR_A "/SELFTEST_ON"))'''
s = s.replace(old_fb, new_fb, 1)
p.write_text(s)
print("v71 written")
PY
grep -n 'vdi inject\|vdi selftest result\|SELFTEST_ON' "$H/h7_preinit_v71.c" | head
