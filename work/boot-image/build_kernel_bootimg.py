#!/usr/bin/env python3
"""Replace the kernel inside a Huawei boot/recovery image, preserving the
stock ramdisk and appended DTB tail byte-for-byte.

Boot layout used by DBY-W09 stock images (verified from the 4.3 package):
  page(4096) | ANDROID! v2 header
             | kernel (gzip Image.gz)
             | ramdisk (gzip cpio, 519986 B)
             | <tail>: everything from the first page after the ramdisk,
                       including a small prefix and the appended base DTBs.

The header's kernel_size is updated; everything else is copied from stock.
"""
import argparse, hashlib, json, pathlib, struct


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--stock", required=True)
    ap.add_argument("--kernel", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--report", default=None)
    ap.add_argument("--partition-size", type=int, default=0,
                    help="if set, pad (or error) to this size")
    a = ap.parse_args()

    stock = pathlib.Path(a.stock).read_bytes()
    assert stock[:8] == b"ANDROID!", "stock image missing ANDROID! magic"
    fields = list(struct.unpack_from("<10I", stock, 8))
    ksize, kaddr, rsize, raddr, ssize, saddr, taddr, page, hver, osver = fields
    assert hver == 2, f"expected header v2, got {hver}"
    ramdisk_off = page + (ksize + page - 1) // page * page
    second_off = ramdisk_off + (rsize + page - 1) // page * page
    tail_off = second_off + (ssize + page - 1) // page * page
    tail = stock[tail_off:]

    kernel = pathlib.Path(a.kernel).read_bytes()
    new_header = bytearray(stock[:page])
    struct.pack_into("<I", new_header, 8, len(kernel))  # kernel_size

    ramdisk = stock[ramdisk_off:ramdisk_off + rsize]
    second = stock[second_off:second_off + ssize]

    body = bytes(new_header) + kernel
    body += b"\0" * ((-len(body)) % page)
    body += ramdisk
    body += b"\0" * ((-len(body)) % page)
    if ssize:
        body += second
        body += b"\0" * ((-len(body)) % page)
    out = body + tail
    if a.partition_size:
        if len(out) > a.partition_size:
            raise SystemExit(f"image {len(out)} > partition {a.partition_size}")
        out += b"\0" * (a.partition_size - len(out))

    outp = pathlib.Path(a.out)
    outp.parent.mkdir(parents=True, exist_ok=True)
    outp.write_bytes(out)

    # re-parse result
    f2 = list(struct.unpack_from("<10I", out, 8))
    r_off = page + (f2[0] + page - 1) // page * page
    ram2 = out[r_off:r_off + f2[2]]
    ram1 = stock[ramdisk_off:ramdisk_off + rsize]
    tail_new_off = r_off + (f2[2] + page - 1) // page * page + (f2[4] + page - 1) // page * page
    report = dict(
        stock=a.stock, stock_sha256=hashlib.sha256(stock).hexdigest(),
        kernel=a.kernel, kernel_size=len(kernel),
        kernel_sha256=hashlib.sha256(kernel).hexdigest(),
        stock_kernel_size=ksize,
        tail_offset_old=tail_off, tail_offset_new=tail_new_off,
        tail_size=len(tail),
        tail_preserved=(out[tail_new_off:tail_new_off + len(tail)] if tail_new_off + len(tail) <= len(out) else b"") == tail,
        ramdisk_preserved=ram1 == ram2,
        ramdisk_sha256=hashlib.sha256(ram2).hexdigest(),
        image_size=len(out), image_sha256=hashlib.sha256(out).hexdigest(),
        header_version=f2[8], page_size=f2[7],
    )
    if not report["ramdisk_preserved"]:
        raise SystemExit("ramdisk not preserved - layout assumption wrong")
    if not report["tail_preserved"]:
        raise SystemExit("dtb tail not preserved - layout assumption wrong")
    print(json.dumps(report, indent=2))
    if a.report:
        pathlib.Path(a.report).write_text(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
