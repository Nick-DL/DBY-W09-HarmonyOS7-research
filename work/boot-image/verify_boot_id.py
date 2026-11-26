#!/usr/bin/env python3
"""Verify the AOSP ANDROID! image id algorithm against the stock recovery.img.

id[32] at header offset 576 == SHA1 over page-padded kernel, ramdisk, second.
"""
import pathlib, struct, hashlib, sys

def pad(b, page):
    return b + b"\0" * ((-len(b)) % page)

def check(path):
    b = pathlib.Path(path).read_bytes()
    assert b[:8] == b"ANDROID!"
    f = list(struct.unpack_from("<10I", b, 8))
    ksize, kaddr, rsize, raddr, ssize, saddr, taddr, page, hver, osver = f
    koff = page
    roff = koff + ((ksize + page - 1) // page) * page
    soff = roff + ((rsize + page - 1) // page) * page
    kernel = b[koff:koff + ksize]
    ramdisk = b[roff:roff + rsize]
    second = b[soff:soff + ssize]
    stored = b[576:608]
    sha = hashlib.sha1()
    sha.update(pad(kernel, page))
    sha.update(pad(ramdisk, page))
    sha.update(pad(second, page))
    calc = sha.digest()
    print(path)
    print("  stored id:", stored.hex())
    print("  calc   id:", calc.hex())
    print("  MATCH" if stored == calc else "  MISMATCH")
    return stored == calc

for p in sys.argv[1:]:
    check(p)
