#!/usr/bin/env python3
"""Locate compressed payloads inside Huawei HARMONY! ramdisk.img and boot.img."""
import sys, re, os

def scan(path, magics):
    size = os.path.getsize(path)
    print(f"=== {path} size={size} ===")
    data = open(path, "rb").read()
    for name, magic in magics.items():
        offs = [m.start() for m in re.finditer(re.escape(magic), data[: min(size, 8 * 1024 * 1024)])]
        print(f"{name:24} magics at: {[hex(o) for o in offs[:8]]} (count first8MB={len(offs)})")
    # cpio newc marker
    offs = [m.start() for m in re.finditer(b"070701", data)]
    print(f"{'cpio-newc':24} at: {[hex(o) for o in offs[:8]]}")
    offs = [m.start() for m in re.finditer(b"TRAILER!!!", data)]
    print(f"{'cpio-trailer':24} at: {[hex(o) for o in offs[:8]]}")
    return data

magics = {
    "gzip": b"\x1f\x8b\x08",
    "xz": b"\xfd7zXZ\x00",
    "lz4-frame": b"\x04\x22\x4d\x18",
    "zstd": b"\x28\xb5\x2f\xfd",
    "bzip2": b"BZh",
    "lzma-alone": b"\x5d\x00\x00",
    "ext4": b"\x53\xef" ,
    "dtb": b"\xd0\x0d\xfe\xed",
    "kernel-arm64": b"ARM\x64",
}
if __name__ == "__main__":
    for p in sys.argv[1:]:
        scan(p, magics)
