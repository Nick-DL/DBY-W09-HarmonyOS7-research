#!/bin/bash
set -u
B=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/wki-w10/W10-base
W=/var/tmp/h7-abi-audit
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit
mkdir -p "$W/ramdisk" "$D/evidence/ramdisk"
echo "=== ramdisk: tail from 0x800 | zcat ==="
tail -c +2049 "$B/ramdisk.img" | zcat > "$W/ramdisk/ramdisk.cpio" 2>/tmp/zcat.err
echo "rc=$? size=$(stat -c %s "$W/ramdisk/ramdisk.cpio")"
file "$W/ramdisk/ramdisk.cpio" 2>/dev/null
head -c 16 "$W/ramdisk/ramdisk.cpio" | xxd
echo "=== cpio listing ==="
cpio -itv < "$W/ramdisk/ramdisk.cpio" 2>/dev/null | head -150
echo "=== extract ==="
rm -rf "$W/ramdisk/root"; mkdir -p "$W/ramdisk/root"
(cd "$W/ramdisk/root" && cpio -idm --quiet < "$W/ramdisk/ramdisk.cpio" 2>/dev/null)
echo "files: $(find "$W/ramdisk/root" -type f | wc -l)"
find "$W/ramdisk/root" -maxdepth 2 -printf '%y %8s %p\n' | head -80
echo "=== rc/cfg/fstab in ramdisk ==="
find "$W/ramdisk/root" \( -name '*.rc' -o -name 'fstab*' -o -name '*.cfg' -o -name 'init' -o -name 'ueventd*' \) -printf '%8s %p\n' 2>/dev/null | head -50
cp -a "$W/ramdisk/root" "$D/evidence/ramdisk/root" 2>/dev/null
echo "=== boot payload: tail from 0x3dac73 | zcat | head 200MB ==="
tail -c +$((0x3dac72 + 1)) "$B/boot.img" | zcat 2>/tmp/zcat2.err | head -c 200000000 > "$W/ramdisk/boot-payload.bin"
echo "rc=$? size=$(stat -c %s "$W/ramdisk/boot-payload.bin")"
file "$W/ramdisk/boot-payload.bin"
strings -a -n 10 "$W/ramdisk/boot-payload.bin" | grep -m 5 'Linux version'
grep -abo 'ARM' "$W/ramdisk/boot-payload.bin" | head -3
echo "=== done ==="
