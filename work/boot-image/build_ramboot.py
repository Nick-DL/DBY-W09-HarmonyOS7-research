#!/usr/bin/env python3
"""Build a complete RAM-boot image (boot.img v2 layout) from:
  - stock boot.img (header, DT block layout)
  - custom kernel Image.gz
  - custom initrd (.gz)
Used to test `fastboot boot <image>` without writing any partition.

Layout of Huawei stock images (verified):
  page(4096) header | kernel(gz) | ramdisk(gz) | tail: base DTB block (4 DTBs)
"""
import argparse, gzip, hashlib, json, pathlib, struct


def parse(b):
    assert b[:8] == b"ANDROID!", "not ANDROID! image"
    f = list(struct.unpack_from("<10I", b, 8))
    ksize, kaddr, rsize, raddr, ssize, saddr, taddr, page, hver, osver = f
    koff = page
    roff = koff + ((ksize + page - 1) // page) * page
    soff = roff + ((rsize + page - 1) // page) * page
    tail_off = soff + ((ssize + page - 1) // page) * page
    return dict(fields=f, ksize=ksize, kaddr=kaddr, rsize=rsize, raddr=raddr,
                ssize=ssize, saddr=saddr, taddr=taddr, page=page, hver=hver,
                osver=osver, header=b[:page], koff=koff, roff=roff, soff=soff, tail_off=tail_off)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--stock-boot", required=True)
    ap.add_argument("--kernel", required=True)
    ap.add_argument("--initrd", required=True, help="gzip cpio initrd")
    ap.add_argument("--out", required=True)
    ap.add_argument("--report", default=None)
    a = ap.parse_args()

    stock = pathlib.Path(a.stock_boot).read_bytes()
    s = parse(stock)
    assert s["hver"] == 2, f"expected header v2, got {s['hver']}"
    tail = stock[s["tail_off"]:]
    # trim trailing zero padding (Huawei pads images to the partition size)
    tail = tail.rstrip(b"\0")
    kernel = pathlib.Path(a.kernel).read_bytes()
    initrd = pathlib.Path(a.initrd).read_bytes()
    assert kernel[:2] == b"\x1f\x8b", "kernel is not gzip"
    assert initrd[:2] == b"\x1f\x8b", "initrd is not gzip"
    gzip.decompress(kernel[:])  # validate

    page = s["page"]
    header = bytearray(s["header"])
    struct.pack_into("<I", header, 8, len(kernel))    # kernel_size
    struct.pack_into("<I", header, 16, len(initrd))   # ramdisk_size

    body = bytes(header) + kernel
    body += b"\0" * ((-len(body)) % page)
    body += initrd
    body += b"\0" * ((-len(body)) % page)
    out = body + tail
    outp = pathlib.Path(a.out)
    outp.parent.mkdir(parents=True, exist_ok=True)
    outp.write_bytes(out)

    # re-parse
    r = parse(out)
    ram_back = out[r["roff"]:r["roff"] + r["rsize"]]
    rep = dict(stock=a.stock_boot, stock_sha256=hashlib.sha256(stock).hexdigest(),
               kernel=a.kernel, kernel_size=len(kernel), kernel_sha256=hashlib.sha256(kernel).hexdigest(),
               initrd=a.initrd, initrd_size=len(initrd), initrd_sha256=hashlib.sha256(initrd).hexdigest(),
               page=page, tail_size=len(tail), image_size=len(out),
               image_sha256=hashlib.sha256(out).hexdigest(),
               ramdisk_preserved=(ram_back == initrd),
               dtb_tail_preserved=(out[r["tail_off"]:r["tail_off"] + len(tail)] == tail))
    if not rep["ramdisk_preserved"] or not rep["dtb_tail_preserved"]:
        raise SystemExit("layout validation failed")
    print(json.dumps(rep, indent=2))
    if a.report:
        pathlib.Path(a.report).write_text(json.dumps(rep, indent=2))


if __name__ == "__main__":
    main()
