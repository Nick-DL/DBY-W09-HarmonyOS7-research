#!/usr/bin/env python3
"""Report ANDROID! header fields of Huawei boot-chain images side by side."""
import sys, struct, pathlib
files = sys.argv[1:]
for path in files:
    b = pathlib.Path(path).read_bytes()
    ok = b[:8] == b'ANDROID!'
    w = struct.unpack_from('<10I', b, 8)
    ksize, kaddr, rsize, raddr, ssize, saddr, taddr, page, ver, osver = w
    print(f'{pathlib.Path(path).name}: magic_ok={ok} size={len(b)}')
    print(f'  kernel_size={ksize} kernel_addr={kaddr:#x} ramdisk_size={rsize} ramdisk_addr={raddr:#x}')
    print(f'  second_size={ssize} second_addr={saddr:#x} tags_addr={taddr:#x} page={page} hdrver={ver} osver={osver:#x}')
    # cmdline in v0/v1 at 64.., v2 608..
    off = 608 if ver == 2 else 64
    cmd = b[off:off+1024].split(b'\0')[0].decode('ascii', 'replace')
    print(f'  cmdline[{off}]={cmd[:160]!r}')
    # extra v2 fields
    if ver == 2:
        rd = struct.unpack_from('<I', b, 8+10*4)[0]
        rdo = struct.unpack_from('<Q', b, 8+11*4)[0]
        hsz = struct.unpack_from('<I', b, 8+13*4)[0] if False else None
        print(f'  recovery_dtbo_size={rd} recovery_dtbo_offset={rdo}')
    # locate sections by scanning for gzip/FDT
    fdt = []
    i = 0
    while True:
        i = b.find(b'\xd0\x0d\xfe\xed', i)
        if i < 0: break
        fdt.append(i); i += 1
    print(f'  FDT count={len(fdt)} offsets={fdt[:12]}')
