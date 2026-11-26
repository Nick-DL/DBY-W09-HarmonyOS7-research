#!/usr/bin/env python3
"""Brute-force candidate algorithms for Huawei's ANDROID! image id field."""
import pathlib, struct, hashlib

def parse(path):
    b = pathlib.Path(path).read_bytes()
    f = list(struct.unpack_from("<10I", b, 8))
    ksize, kaddr, rsize, raddr, ssize, saddr, taddr, page, hver, osver = f
    koff = page
    roff = koff + ((ksize + page - 1) // page) * page
    soff = roff + ((rsize + page - 1) // page) * page
    toff = soff + ((ssize + page - 1) // page) * page
    return dict(b=b, f=f, ksize=ksize, rsize=rsize, ssize=ssize, page=page,
                koff=koff, roff=roff, soff=soff, toff=toff, stored=b[576:596])

def pad(x, n):
    return x + b"\0" * ((-len(x)) % n)

def candidates(d):
    b = d["b"]; page = d["page"]
    kernel = b[d["koff"]:d["koff"] + d["ksize"]]
    ramdisk = b[d["roff"]:d["roff"] + d["rsize"]]
    second = b[d["soff"]:d["soff"] + d["ssize"]]
    hdr_page = bytearray(b[:page]); hdr_page[576:608] = b"\0" * 32
    hdr_1632 = bytes(hdr_page[:1632])
    whole_zero_id = bytes(hdr_page) + b[page:]
    yield "pad(k)+pad(r)+pad(s)", hashlib.sha1(pad(kernel,page)+pad(ramdisk,page)+pad(second,page)).digest()
    yield "k+r+s", hashlib.sha1(kernel+ramdisk+second).digest()
    yield "pad(k)+pad(r)", hashlib.sha1(pad(kernel,page)+pad(ramdisk,page)).digest()
    yield "hdr1632_zero+pad(k)+pad(r)+pad(s)", hashlib.sha1(hdr_1632+pad(kernel,page)+pad(ramdisk,page)+pad(second,page)).digest()
    yield "hdrpage_zero+pad(k)+pad(r)+pad(s)", hashlib.sha1(bytes(hdr_page)+pad(kernel,page)+pad(ramdisk,page)+pad(second,page)).digest()
    yield "whole_image_zero_id", hashlib.sha1(whole_zero_id).digest()
    yield "whole_image_zero_id_trim", hashlib.sha1(whole_zero_id[:d["toff"]]).digest()
    yield "hdr1632_zero+k+r+s", hashlib.sha1(hdr_1632+kernel+ramdisk+second).digest()

for p in ["/mnt/d/MatePad11/DBY_W09_HarmonyOS_4.3_GMS_By_WQSQW/images/recovery.img",
          "/mnt/d/MatePad11/DBY_W09_HarmonyOS_4.3_GMS_By_WQSQW/images/boot.img"]:
    d = parse(p)
    print("==", p, "stored", d["stored"].hex())
    for name, dig in candidates(d):
        mark = "  <== MATCH" if dig[:20] == d["stored"] else ""
        print(f"   {name:42s} {dig.hex()[:40]}{mark}")
