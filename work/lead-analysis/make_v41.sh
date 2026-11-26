#!/bin/bash
# v41:
#  - mount binderfs at /usr/dev/binderfs + symlinks (binder/hwbinder/vndbinder)
#  - override samgr_standard.cfg without "critical" (samgr has critical:[1,1,60],
#    so its first crash triggers ExecReboot("panic") = our early reset)
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v40.c" "$H/h7_preinit_v41.c"
python3 - "$H/h7_preinit_v41.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# 1) helper: copy /usr/system/etc/init/<name> to overlay upper, skipping lines with needle
anchor = 'static void neutralise_cfg(const char *name) {'
helper = '''/* copy /usr/system/etc/init/<name> into the overlay upper dir, dropping every
 * line that contains <needle> (used to strip critical flags from cfg files). */
static void override_cfg_drop(const char *name, const char *needle) {
    char src[160], dst[160];
    int n = 0;
    const char *pre = "/usr/system/etc/init/";
    while (*pre) src[n++] = *pre++;
    const char *q = name;
    while (*q) src[n++] = *q++;
    src[n] = 0;
    int m = 0;
    const char *pre2 = "/mnt/ovl/upper/system/etc/init/";
    while (*pre2) dst[m++] = *pre2++;
    q = name;
    while (*q) dst[m++] = *q++;
    dst[m] = 0;
    int in = open_rd(src);
    if (in < 0) { mlog("override cfg src fail", in); return; }
    static char buf[32768];
    i64 len = sys3(SYS_read, in, (i64)buf, 32767);
    sys1(SYS_close, in);
    if (len <= 0) { mlog("override cfg read", len); return; }
    buf[len] = 0;
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/ovl/upper/system/etc/init", 0755);
    int out = open_wr(dst);
    if (out < 0) { mlog("override cfg dst fail", out); return; }
    i64 nl = slen(needle);
    i64 start = 0, dropped = 0;
    for (i64 i = 0; i <= len; i++) {
        if (i == len || buf[i] == '\\n') {
            i64 l = i - start;
            int skip = 0;
            for (i64 k = start; k + nl <= start + l && !skip; k++) {
                int mt = 1;
                for (i64 z = 0; z < nl; z++) if (buf[k + z] != needle[z]) { mt = 0; break; }
                if (mt) skip = 1;
            }
            if (skip) dropped++;
            else {
                if (l > 0) sys3(SYS_write, out, (i64)(buf + start), l);
                sys3(SYS_write, out, (i64)"\\n", 1);
            }
            start = i + 1;
        }
    }
    sys1(SYS_fsync, out);
    sys1(SYS_close, out);
    mlog("override cfg dropped", dropped);
}

'''
s = s.replace(anchor, helper + anchor, 1)

# 2) binderfs mount + symlinks after the real-node block
anchor2 = '    /* fake nodes for the Kirin devices'
if anchor2 not in s:
    anchor2 = '    /* real device nodes inside the H7 root'
idx = s.index('mlog("real dev nodes ok", ok);')
end = s.index('    }', idx) + len('    }')
binder_code = '''
    /* binderfs gives real binder devices on this kernel (major 484 is binderfs) */
    {
        sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/dev/binderfs", 0755);
        i64 mb = sys6(SYS_mount, (i64)"binder", (i64)"/usr/dev/binderfs",
                      (i64)"binderfs", 0, 0, 0);
        mlog("mount binderfs", mb);
        if (mb == 0) {
            SYS_UNLINK_DEV("/usr/dev/binder");
            SYS_UNLINK_DEV("/usr/dev/hwbinder");
            SYS_UNLINK_DEV("/usr/dev/vndbinder");
            sys3(SYS_symlinkat, (i64)"binderfs/binder", AT_FDCWD, (i64)"/usr/dev/binder");
            sys3(SYS_symlinkat, (i64)"binderfs/hwbinder", AT_FDCWD, (i64)"/usr/dev/hwbinder");
            sys3(SYS_symlinkat, (i64)"binderfs/vndbinder", AT_FDCWD, (i64)"/usr/dev/vndbinder");
            mlog("binderfs symlinks", 1);
        }
    }'''
s = s[:end] + binder_code + s[end:]

# 3) call override for samgr cfg
anchor3 = '    neutralise_cfg("boot_detector.cfg");'
assert anchor3 in s
s = s.replace(anchor3, anchor3 + '\n    override_cfg_drop("samgr_standard.cfg", "\\"critical\\"");', 1)

# 4) define helper macro for unlink at top (after other defines)
s = s.replace('#define SYS_fchmodat 53', '#define SYS_fchmodat 53\n#define SYS_symlinkat 36\n#define SYS_UNLINK_DEV(p) sys3(SYS_unlinkat, AT_FDCWD, (i64)(p), 0)')
p.write_text(s)
print("v41 written")
PY
grep -n 'mount binderfs\|override_cfg_drop\|SYS_symlinkat 36' "$H/h7_preinit_v41.c" | head
