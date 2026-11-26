#!/bin/bash
# v42: strip "critical" from ALL /system/etc/init/*.cfg via overlay override.
# H7 init reboots the device (ExecReboot panic) whenever a critical service
# crashes; during bring-up that aborts our whole 280 s diagnostic window.
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v41.c" "$H/h7_preinit_v42.c"
python3 - "$H/h7_preinit_v42.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

anchor = 'static void mask_cfg_dirs(void) {'
helper = '''/* strip critical flags from every cfg in /system/etc/init (overlay copies) */
static int cfg_name_is(const char *n, const char *suf) {
    i64 nl = 0, sl = 0;
    while (n[nl]) nl++;
    while (suf[sl]) sl++;
    if (nl <= sl) return 0;
    for (i64 i = 0; i < sl; i++) if (n[nl - sl + i] != suf[i]) return 0;
    return 1;
}
static void strip_critical_all(void) {
    int df = open_dir("/usr/system/etc/init");
    if (df < 0) { mlog("strip critical: no dir", df); return; }
    int done = 0;
    for (;;) {
        char db[2048];
        i64 n = sys3(SYS_getdents64, df, (i64)db, 2048);
        if (n <= 0) break;
        i64 off = 0;
        while (off < n) {
            unsigned short reclen = (unsigned short)(((unsigned char)db[off + 16]) |
                                                     ((unsigned short)((unsigned char)db[off + 17]) << 8));
            if (reclen < 20) break;
            const char *name = db + off + 19;
            if (cfg_name_is(name, ".cfg")) {
                override_cfg_drop(name, "\\"critical\\"");
                done++;
            }
            off += reclen;
        }
    }
    sys1(SYS_close, df);
    mlog("strip critical cfgs", done);
}

'''
s = s.replace(anchor, helper + anchor, 1)

anchor2 = '    neutralise_cfg("boot_detector.cfg");'
assert anchor2 in s
s = s.replace(anchor2, '    strip_critical_all();\n' + anchor2, 1)
p.write_text(s)
print("v42 written")
PY
grep -n 'strip_critical_all\|strip critical cfgs' "$H/h7_preinit_v42.c" | head
