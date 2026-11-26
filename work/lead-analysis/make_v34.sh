#!/bin/bash
# v34: skip "mksandbox chipset" in init.cfg via overlay override (isolate stall cause).
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v33.c" "$H/h7_preinit_v34.c"
python3 - "$H/h7_preinit_v34.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# add patch_init_cfg before logger_child or any convenient place before _start
anchor = 'static void logger_child(const char *km_path, const char *snap_path) {'
helper = '''/* write a modified /system/etc/init.cfg into the overlay upper dir:
 * drop the "mksandbox chipset" command to test whether the chipset sandbox
 * sub-init handshake is what stalls the H7 init stage machine. */
static void patch_init_cfg(void) {
    int in = open_rd("/usr/system/etc/init.cfg");
    if (in < 0) { mlog("patch initcfg in fail", in); return; }
    static char buf[32768];
    i64 n = sys3(SYS_read, in, (i64)buf, 32767);
    sys1(SYS_close, in);
    if (n <= 0) { mlog("patch initcfg read", n); return; }
    buf[n] = 0;
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/ovl/upper/system", 0755);
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/ovl/upper/system/etc", 0755);
    int out = open_wr("/mnt/ovl/upper/system/etc/init.cfg");
    if (out < 0) { mlog("patch initcfg out fail", out); return; }
    const char *needle = "mksandbox chipset";
    i64 nl = 17;
    i64 removed = 0, kept = 0;
    i64 start = 0;
    for (i64 i = 0; i <= n; i++) {
        if (i == n || buf[i] == '\\n') {
            i64 len = i - start;
            int skip = 0;
            for (i64 k = start; k + nl <= start + len && !skip; k++) {
                int m = 1;
                for (i64 z = 0; z < nl; z++) if (buf[k + z] != needle[z]) { m = 0; break; }
                if (m) skip = 1;
            }
            if (skip) removed++;
            else {
                if (len > 0) sys3(SYS_write, out, (i64)(buf + start), len);
                sys3(SYS_write, out, (i64)"\\n", 1);
                kept++;
            }
            start = i + 1;
        }
    }
    sys1(SYS_fsync, out);
    sys1(SYS_close, out);
    mlog("patch initcfg removed", removed);
    mlog("patch initcfg kept", kept);
}

'''
s = s.replace(anchor, helper + anchor, 1)

# call it right before ring_write("=== CHROOT TO /usr ===")
anchor2 = '    ring_write("=== CHROOT TO /usr ===\\n", 23);'
assert anchor2 in s
s = s.replace(anchor2, '    patch_init_cfg();\n' + anchor2, 1)
p.write_text(s)
print("v34 written")
PY
grep -n 'patch_init_cfg' "$H/h7_preinit_v34.c" | head
