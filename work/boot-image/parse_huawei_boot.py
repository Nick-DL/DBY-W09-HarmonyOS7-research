#!/usr/bin/env python3
"""Parse a Huawei Android boot image (v0/v2) and split kernel/ramdisk/appended DTBs.

Usage:
  python3 parse_huawei_boot.py <image> <outdir>
Writes kernel.bin, ramdisk.bin, second.bin (if any), dtb_XX.dtb files and a
JSON summary, then prints the summary.
"""
import json, pathlib, struct, sys


def main():
    img = pathlib.Path(sys.argv[1])
    outdir = pathlib.Path(sys.argv[2])
    outdir.mkdir(parents=True, exist_ok=True)
    b = img.read_bytes()
    assert b[:8] == b"ANDROID!", "not ANDROID! image"
    fields = list(struct.unpack_from("<10I", b, 8))
    ksize, kaddr, rsize, raddr, ssize, saddr, taddr, page, hver, osver = fields
    info = dict(image=str(img), size=len(b), header_version=hver, page_size=page,
                kernel_size=ksize, ramdisk_size=rsize, second_size=ssize,
                kernel_addr=hex(kaddr), ramdisk_addr=hex(raddr), tags_addr=hex(taddr),
                os_version=hex(osver))
    start = page
    kernel = b[start:start + ksize]
    (outdir / "kernel.bin").write_bytes(kernel)
    start += (ksize + page - 1) // page * page
    ramdisk = b[start:start + rsize]
    (outdir / "ramdisk.bin").write_bytes(ramdisk)
    start += (rsize + page - 1) // page * page
    second = b[start:start + ssize]
    if ssize:
        (outdir / "second.bin").write_bytes(second)
    start += (ssize + page - 1) // page * page
    info["tail_offset"] = start
    # scan for FDT magic from tail
    tail_end = len(b)
    fdt_offsets = []
    i = start
    while i < tail_end:
        j = b.find(b"\xd0\x0d\xfe\xed", i)
        if j < 0:
            break
        fdt_offsets.append(j)
        i = j + 4
    dtbs = []
    for idx, off in enumerate(fdt_offsets):
        # flatten by finding total size from FDT header
        if off + 40 > len(b):
            break
        totalsize = struct.unpack_from(">I", b, off + 4)[0]
        if off + totalsize > len(b) or totalsize < 100:
            dtbs.append(dict(index=idx, offset=off, totalsize=totalsize, note="bad size"))
            continue
        fn = outdir / f"dtb_{idx:02d}.dtb"
        fn.write_bytes(b[off:off + totalsize])
        dtbs.append(dict(index=idx, offset=off, totalsize=totalsize, file=fn.name))
    info["appended_fdt_offsets"] = fdt_offsets
    info["dtbs"] = dtbs
    (outdir / "summary.json").write_text(json.dumps(info, indent=2))
    print(json.dumps(info, indent=2))


if __name__ == "__main__":
    main()
