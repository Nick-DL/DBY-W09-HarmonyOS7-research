#!/bin/bash
set -u
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit
E=$D/elf
L=$D/evidence/listings
echo "=== H7 graphic/GPU stack libs in system listing ==="
grep -E 'libmali|libEGL|libGLES|libgbm|libvulkan|libgralloc|liballocator|libdmabuf|libdisplay_buffer|libcomposer|librender_service|libsurface' "$L/system-full.txt" | head -50
echo
echo "=== H7 ion/dma_heap strings in graphics libs ==="
for f in $(find "$E" -name '*allocator*' -o -name '*display*' -o -name '*composer*' -o -name '*graphic*' | head -20); do
  echo "--- $f"
  strings -a -n 5 "$f" | grep -iE '/dev/(ion|dma_heap|dma_heap/[a-z]|dma-buf|mali|dri|kgsl|graphics)|dmabuf|dma_heap|gralloc|ion_' | sort -u | head -12
done
echo
echo "=== all ELFs: ioctl with _IOW('A',5,260) pattern (0x41044105) ==="
for f in $(find "$E" -type f); do
  llvm-objdump -d --no-show-raw-insn "$f" 2>/dev/null | grep -lE 'movk\s+w[0-9]+, #0x4104, lsl #16' >/dev/null 2>&1 && echo "HIT $f"
done 2>/dev/null | head -20
echo
echo "=== search movk #0x4104 in init disasm context ==="
llvm-objdump -d --no-show-raw-insn "$E/system/bin/init" 2>/dev/null | grep -n 'movk.*#0x4104' | head
echo
echo "=== init syscall/ioctl interesting string references (binder/token/fs modules) ==="
strings -a -n 6 "$E/system/bin/init" | grep -iE 'binder|BINDER|token_id|access_token|hvb|dm-|snapshot|loop|seccomp|hmfs|f2fs|ext4|erofs|md5|sha256|watchdog|reboot|finit|insmod' | head -80
