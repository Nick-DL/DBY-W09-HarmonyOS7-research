#!/bin/bash
set -u
B=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/wki-w10/W10-base
W=/var/tmp/h7-abi-audit
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit
mkdir -p "$W/ramdisk" "$D/evidence/ramdisk"
echo "=== extract gzip payload of ramdisk.img at 0x800 ==="
dd if="$B/ramdisk.img" bs=1 skip=2048 2>/dev/null | zcat > "$W/ramdisk/ramdisk.cpio" 2>/tmp/zcat.err
echo "zcat rc=$? size=$(stat -c %s "$W/ramdisk/ramdisk.cpio" 2>/dev/null) err=$(cat /tmp/zcat.err | head -2)"
file "$W/ramdisk/ramdisk.cpio"
echo "=== cpio listing (first 120) ==="
cpio -itv < "$W/ramdisk/ramdisk.cpio" 2>/dev/null | head -120
echo "=== extract ramdisk ==="
mkdir -p "$W/ramdisk/root"
(cd "$W/ramdisk/root" && cpio -idm < "$W/ramdisk/ramdisk.cpio" 2>/dev/null)
echo "extracted files: $(find "$W/ramdisk/root" -type f | wc -l)"
find "$W/ramdisk/root" -maxdepth 2 | head -60
echo "=== find init/fstab/rc in ramdisk ==="
find "$W/ramdisk/root" -maxdepth 3 \( -name 'init*' -o -name 'fstab*' -o -name '*.rc' -o -name '*.cfg' -o -name 'ueventd*' \) -printf '%s %p\n' 2>/dev/null | head -40
echo "=== boot.img gzip at 0x3dac72 ==="
dd if="$B/boot.img" bs=1 skip=$((0x3dac72)) 2>/dev/null | zcat > "$W/ramdisk/boot-payload.bin" 2>/tmp/zcat2.err
echo "rc=$? size=$(stat -c %s "$W/ramdisk/boot-payload.bin" 2>/dev/null)"
file "$W/ramdisk/boot-payload.bin"
echo "=== Linux version string from boot payload ==="
strings -a -n 10 "$W/ramdisk/boot-payload.bin" 2>/dev/null | grep -m 5 'Linux version'
echo "=== kernel magic in boot payload (ARM64) ==="
grep -abo 'ARM\x64' "$W/ramdisk/boot-payload.bin" 2>/dev/null | head -3
echo "=== faccessat function region ==="
llvm-objdump -d --no-show-raw-insn "$D/elf/system/lib/ld-musl-aarch64.so.1" 2>/dev/null | sed -n '/<faccessat>:/,/^$/p' | head -80
