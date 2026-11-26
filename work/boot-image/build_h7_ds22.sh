#!/bin/bash
set -eu
BI=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image
# ensure v27 is the cleaned version (idempotent: rebuild from v26 then strip correctly)
cp "$BI/h7/h7_preinit_v26.c" "$BI/h7/h7_preinit_v27.c"
python3 - "$BI/h7/h7_preinit_v27.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()
start = s.index('    /* fake hilog socket inside the new root */')
end = s.index('    /* logger child */', start)
new = '''    /* v27: do NOT bind a fake hilog socket: the real H7 hilogd must own
     * /dev/unix/socket/hilogInput; its logs then land under /data/log. */
    int sock = -1, dumpfd = -1, txtfd = -1;
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/dev/unix", 0777);
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/dev/unix/socket", 0777);
    mlog("hilog fake socket disabled", 1);

'''
s = s[:start] + new + s[end:]
p.write_text(s)
print("v27 regenerated")
PY
DEAD=280
OUT="$BI/../outputs/candidate-h7-ds22"
STOCKRD=/mnt/d/MatePad11/DBY_W09_HarmonyOS_4.3_GMS_By_WQSQW/images/recovery_ramdisk.img
TREE="$OUT/initramfs"
rm -rf "$OUT"; mkdir -p "$TREE"
CFLAGS="-target aarch64-linux-gnu -nostdlib -static -O2 -fno-stack-protector -fno-builtin -fuse-ld=lld -Wl,-e,_start"
clang $CFLAGS -o "$OUT/init" "$BI/h7/h7_preinit_v27.c"
cp "$BI/h7/stubs/libinit_bootDetector.z.so" "$TREE/stub_bootdetector.so"
cp "$BI/h7/stubs/libh7trace_lite.so" "$TREE/trace_lite.so"
cp "$OUT/init" "$TREE/init"
chmod 755 "$TREE/init"
sha256sum "$TREE/init" "$TREE/stub_bootdetector.so" "$TREE/trace_lite.so" | tee "$OUT/hashes.txt"
python3 "$BI/pack_initrd.py" "$TREE" /var/tmp/h7-ds22.cpio
gzip -9 -n -c /var/tmp/h7-ds22.cpio > /var/tmp/h7-ds22.cpio.gz
python3 - "$STOCKRD" /var/tmp/h7-ds22.cpio.gz "$OUT/recovery_ramdisk-h7-ds22.img" 37748736 <<'PY'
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
sha256sum "$OUT/recovery_ramdisk-h7-ds22.img" | tee -a "$OUT/hashes.txt"
