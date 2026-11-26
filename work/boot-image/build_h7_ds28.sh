#!/bin/bash
# Build ds28: v32 preinit = v27 + debugfs mount + printk max + DRM screen log (debug dump).
set -eu
BI=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image
cp "$BI/h7/h7_preinit_v27.c" "$BI/h7/h7_preinit_v32.c"
python3 - "$BI/h7/h7_preinit_v32.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()
if '#define SYS_mmap' not in s:
    s = s.replace('#define SYS_ioctl 29', '#define SYS_mmap 222\n#define SYS_ioctl 29')
idx = s.index('void _start(void) {')
s = s[:idx] + '#include "fb_screen.h"\n\n' + s[idx:]

# mount debugfs + raise printk + enable drm debug right after sysfs mount
old = '    sys6(SYS_mount, (i64)"sysfs", (i64)"/sys", (i64)"sysfs", 0, 0, 0);'
assert old in s
new = old + '''
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/dbg", 0755);
    sys6(SYS_mount, (i64)"debugfs", (i64)"/mnt/dbg", (i64)"debugfs", 0, 0, 0);
    {   /* raise kernel log level + DRM debug so SDE errors become visible */
        int pf = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/proc/sys/kernel/printk", 1, 0, 0, 0);
        if (pf >= 0) { sys3(SYS_write, pf, (i64)"8 8 8 8", 7); sys1(SYS_close, pf); }
        int df = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/sys/module/drm/parameters/debug", 1, 0, 0, 0);
        if (df >= 0) { sys3(SYS_write, df, (i64)"0x1f", 4); sys1(SYS_close, df); }
    }'''
s = s.replace(old, new, 1)

old2 = '''    /* logger child */
    {
        i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
        if (pid == 0) { logger_child("/mnt/cache/h7-bringup/h7-kmsg-ds.txt", "/mnt/cache/h7-bringup/h7-snap-ds.txt"); sys1(SYS_exit, 0); }
        mlog("logger pid", pid);
    }'''
assert old2 in s
new2 = old2 + '''

    /* DRM/framebuffer live-log child (draws boot progress on the panel) */
    {
        i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
        if (pid == 0) { fb_screen_child(); sys1(SYS_exit, 0); }
        mlog("fb log pid", pid);
    }'''
s = s.replace(old2, new2, 1)
p.write_text(s)
print("v32 written")
PY
ROOT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
OUT="$ROOT/outputs/candidate-h7-ds28"
STOCKRD=/mnt/d/MatePad11/DBY_W09_HarmonyOS_4.3_GMS_By_WQSQW/images/recovery_ramdisk.img
TREE="$OUT/initramfs"
rm -rf "$OUT"; mkdir -p "$TREE"
CFLAGS="-target aarch64-linux-gnu -nostdlib -static -O2 -fno-stack-protector -fno-builtin -fuse-ld=lld -Wl,-e,_start"
clang $CFLAGS -I"$BI/h7" -o "$OUT/init" "$BI/h7/h7_preinit_v32.c"
cp "$BI/h7/stubs/libinit_bootDetector.z.so" "$TREE/stub_bootdetector.so"
cp "$BI/h7/stubs/libh7trace_lite.so" "$TREE/trace_lite.so"
cp "$OUT/init" "$TREE/init"
chmod 755 "$TREE/init"
sha256sum "$TREE/init" "$TREE/stub_bootdetector.so" "$TREE/trace_lite.so" | tee "$OUT/hashes.txt"
python3 "$BI/pack_initrd.py" "$TREE" /var/tmp/h7-ds28.cpio
gzip -9 -n -c /var/tmp/h7-ds28.cpio > /var/tmp/h7-ds28.cpio.gz
python3 - "$STOCKRD" /var/tmp/h7-ds28.cpio.gz "$OUT/recovery_ramdisk-h7-ds28.img" 37748736 <<'PY'
import sys, pathlib, struct, hashlib, gzip
stock = pathlib.Path(sys.argv[1]).read_bytes()
gz = pathlib.Path(sys.argv[2]).read_bytes()
outp = pathlib.Path(sys.argv[3]); part = int(sys.argv[4])
assert stock[:8] == b'ANDROID!'
fields = list(struct.unpack_from('<10I', stock, 8))
page = fields[7]
hdr = bytearray(stock[:page])
struct.pack_into('<I', hdr, 16, len(gz))
img = bytes(hdr) + gz
if len(img) > part: raise SystemExit('too large')
img += b'\0' * (part - len(img))
outp.write_bytes(img)
d = gzip.decompress(img[page:page+len(gz)])
assert d[:6] == b'070701'
print(f'page={page} gz={len(gz)} cpio={len(d)} image={len(img)} sha256={hashlib.sha256(img).hexdigest()}')
PY
sha256sum "$OUT/recovery_ramdisk-h7-ds28.img" | tee -a "$OUT/hashes.txt"
