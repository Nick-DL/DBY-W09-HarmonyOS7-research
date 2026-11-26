#!/bin/bash
set -u
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit
B=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/wki-w10/W10-base
E=$D/elf
echo "=== ramdisk/boot magic scan ==="
python3 "$D/scripts/scan_image_magics.py" "$B/ramdisk.img" 2>&1 | head -25
echo
echo "=== boot.img head hexdump ==="
xxd -l 512 "$B/boot.img"
echo
echo "=== boot.img magic scan (first 8MB) ==="
python3 "$D/scripts/scan_image_magics.py" "$B/boot.img" 2>&1 | head -25
echo
echo "=== ramdisk HARMONY header interpretation (first 0x1200 markers) ==="
python3 - <<'EOF'
import struct
p="/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/wki-w10/W10-base/ramdisk.img"
d=open(p,'rb').read()
print("magic:", d[:8])
for off in (8,16,24,32):
    print(f"u64@{off:#x} = {struct.unpack_from('<Q', d, off)[0]:#x}  u32s={struct.unpack_from('<II', d, off)}")
# find compressed payload: look for gzip/xz/zstd/lz4 headers after 0x1000
import re
for name, magic in [("gzip",b"\x1f\x8b\x08"),("xz",b"\xfd7zXZ\x00"),("zstd",b"\x28\xb5\x2f\xfd"),("lz4",b"\x04\x22\x4d\x18"),("cpio",b"070701")]:
    idx=[m.start() for m in re.finditer(re.escape(magic), d[:0x100000])]
    print(name, [hex(i) for i in idx[:6]])
print("len:", len(d))
EOF
