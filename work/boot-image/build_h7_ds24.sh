#!/bin/bash
# Build ds23: v28 preinit = v27 + framebuffer live-log child.
set -eu
BI=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image
cp "$BI/h7/h7_preinit_v27.c" "$BI/h7/h7_preinit_v28.c"
python3 - "$BI/h7/h7_preinit_v28.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

if '#define SYS_mmap' not in s:
    s = s.replace('#define SYS_ioctl 29', '#define SYS_mmap 222\n#define SYS_ioctl 29')

anchor = 'void _start(void) {'
idx = s.index(anchor)
s = s[:idx] + '#include "fb_screen.h"\n\n' + s[idx:]

old = '''    /* logger child */
    {
        i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
        if (pid == 0) { logger_child("/mnt/cache/h7-bringup/h7-kmsg-ds.txt", "/mnt/cache/h7-bringup/h7-snap-ds.txt"); sys1(SYS_exit, 0); }
        mlog("logger pid", pid);
    }'''
assert old in s, "logger block not found"
new = old + '''

    /* framebuffer live-log child (draws boot progress on the panel) */
    {
        i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
        if (pid == 0) { fb_screen_child(); sys1(SYS_exit, 0); }
        mlog("fb log pid", pid);
    }'''
s = s.replace(old, new, 1)
p.write_text(s)
print("v28 written")
PY
grep -n 'fb_screen_child\|fb_screen.h\|SYS_mmap' "$BI/h7/h7_preinit_v28.c" | head

ROOT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
OUT="$ROOT/outputs/candidate-h7-ds24"
STOCKRD=/mnt/d/MatePad11/DBY_W09_HarmonyOS_4.3_GMS_By_WQSQW/images/recovery_ramdisk.img
TREE="$OUT/initramfs"
rm -rf "$OUT"; mkdir -p "$TREE"
CFLAGS="-target aarch64-linux-gnu -nostdlib -static -O2 -fno-stack-protector -fno-builtin -fuse-ld=lld -Wl,-e,_start"
clang $CFLAGS -I"$BI/h7" -o "$OUT/init" "$BI/h7/h7_preinit_v28.c"
cp "$BI/h7/stubs/libinit_bootDetector.z.so" "$TREE/stub_bootdetector.so"
cp "$BI/h7/stubs/libh7trace_lite.so" "$TREE/trace_lite.so"
cp "$OUT/init" "$TREE/init"
chmod 755 "$TREE/init"
sha256sum "$TREE/init" "$TREE/stub_bootdetector.so" "$TREE/trace_lite.so" | tee "$OUT/hashes.txt"
python3 "$BI/pack_initrd.py" "$TREE" /var/tmp/h7-ds24.cpio
gzip -9 -n -c /var/tmp/h7-ds24.cpio > /var/tmp/h7-ds24.cpio.gz
python3 - "$STOCKRD" /var/tmp/h7-ds24.cpio.gz "$OUT/recovery_ramdisk-h7-ds24.img" 37748736 <<'PY'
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
sha256sum "$OUT/recovery_ramdisk-h7-ds24.img" | tee -a "$OUT/hashes.txt"
