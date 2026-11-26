#!/bin/bash
# v45: install reboot() LD_PRELOAD trap + stub libtimer_init.z.so (15s boot timer?)
# into the overlay upper BEFORE the overlay is mounted (raw upper is safe then).
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v44.c" "$H/h7_preinit_v45.c"
python3 - "$H/h7_preinit_v45.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# helper to install a file from initramfs root into upperdir (pre-overlay-mount)
anchor = '/* helper: copy file to target path */'
if anchor not in s:
    anchor = '/* write a modified /system/etc/init.cfg into the overlay upper dir:'
helper = '''/* copy an initramfs file to a target path (used before overlay mount) */
static i64 copy_file(const char *src, const char *dst) {
    int sf = open_rd(src);
    if (sf < 0) return -1;
    int df = open_wr(dst);
    if (df < 0) { sys1(SYS_close, sf); return -2; }
    i64 total = 0;
    for (;;) {
        char b[8192];
        i64 n = sys3(SYS_read, sf, (i64)b, 8192);
        if (n <= 0) break;
        sys3(SYS_write, df, (i64)b, n);
        total += n;
    }
    sys1(SYS_fsync, df);
    sys1(SYS_close, df);
    sys1(SYS_close, sf);
    return total;
}

'''
s = s.replace(anchor, helper + anchor, 1)

# inside the pre-overlay stub block: add autorun dir + timer stub + reboot trap + trace helper
old = '''        int sf = open_rd("/stub_bootdetector.so");'''
assert old in s
new = '''        sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/ovl/upper/system/lib64/init/autorun", 0755);
        mlog("stub timer bytes", copy_file("/stub_bootdetector.so",
              "/mnt/ovl/upper/system/lib64/init/autorun/libtimer_init.z.so"));
        mlog("trap bytes", copy_file("/reboot_trap.so",
              "/mnt/ovl/upper/system/lib64/reboot_trap.so"));
        int sf = open_rd("/stub_bootdetector.so");'''
s = s.replace(old, new, 1)

# LD_PRELOAD includes the reboot trap
s = s.replace('envp[2] = (char *)"LD_PRELOAD=/system/lib64/trace_lite.so";',
              'envp[2] = (char *)"LD_PRELOAD=/system/lib64/trace_lite.so:/system/lib64/reboot_trap.so";')
p.write_text(s)
print("v45 written")
PY
grep -n 'copy_file\|reboot_trap\|libtimer_init' "$H/h7_preinit_v45.c" | head
