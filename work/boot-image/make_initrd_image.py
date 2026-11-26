#!/usr/bin/env python3
"""Build a plain initrd ANDROID! image (v0) from a directory tree.

Used for the custom `recovery_ramdisk` bringup image:
  - cpio newc of the given files (paths relative to root, leading / optional)
  - gzip payload
  - ANDROID! header copied from a stock image (only ramdisk_size patched)
  - padded to the exact partition size

Usage:
  python3 make_initrd_image.py --root <dir> --header-from stock.img \
      --partition-size 37748736 --out recovery_ramdisk-bringup.img
"""
import argparse, gzip, hashlib, json, pathlib, stat, struct

CPIO_MAGIC = b"070701"


def parse_android(blob):
    assert blob[:8] == b"ANDROID!"
    fields = list(struct.unpack_from("<10I", blob, 8))
    ksize, kaddr, rsize, raddr, ssize, saddr, taddr, page, hver, osver = fields
    return dict(fields=fields, page=page, hver=hver, ksize=ksize, rsize=rsize,
                header=blob[:page])


def cpio_entry(name: str, mode: int, data: bytes, ino: int, uid=0, gid=0,
               nlink=1, mtime=0, rdev=(0, 0)) -> bytes:
    nm = name.encode() + b"\0"
    hdr = (CPIO_MAGIC + b"%08X" % ino + b"%08X" % mode + b"%08X" % uid +
           b"%08X" % gid + b"%08X" % nlink + b"%08X" % mtime +
           b"%08X" % len(data) + b"%08X" % 0 + b"%08X" % 0 +
           b"%08X" % rdev[0] + b"%08X" % rdev[1] +
           b"%08X" % len(nm) + b"%08X" % 0)
    out = bytearray(hdr)
    out += nm
    out += b"\0" * ((-(110 + len(nm))) % 4)
    out += data
    out += b"\0" * ((-len(data)) % 4)
    return bytes(out)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--root", required=True, help="directory whose contents become /")
    ap.add_argument("--header-from", required=True, help="stock ANDROID! image for header fields")
    ap.add_argument("--partition-size", type=int, required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--report", default=None)
    a = ap.parse_args()

    root = pathlib.Path(a.root)
    entries = []
    paths = sorted(root.rglob("*"), key=lambda p: (len(p.parts), str(p)))
    for p in paths:
        rel = "/" + str(p.relative_to(root)).replace("\\", "/")
        st = p.lstat()
        if stat.S_ISDIR(st.st_mode):
            entries.append((rel, stat.S_IFDIR | (st.st_mode & 0o7777), b""))
        elif stat.S_ISREG(st.st_mode):
            entries.append((rel, stat.S_IFREG | (st.st_mode & 0o7777), p.read_bytes()))
        else:
            raise SystemExit(f"unsupported file type: {p}")
    cpio = bytearray()
    for i, (name, mode, data) in enumerate(entries, start=1):
        cpio += cpio_entry(name, mode, data, i)
    nm = b"TRAILER!!!\0"
    hdr = (CPIO_MAGIC + b"0" * 8 + b"%08X" % (stat.S_IFREG) + b"0" * 8 * 4 +
           b"%08X" % len(nm) + b"0" * 8)
    # build trailer entry with correct field count
    nm = b"TRAILER!!!\0"
    tr = (CPIO_MAGIC + b"%08X" % 0 + b"%08X" % 0 + b"%08X" % 0 + b"%08X" % 0 +
          b"%08X" % 1 + b"%08X" % 0 + b"%08X" % 0 + b"%08X" % 0 + b"%08X" % 0 +
          b"%08X" % 0 + b"%08X" % 0 + b"%08X" % len(nm) + b"%08X" % 0)
    cpio += tr + nm
    cpio += b"\0" * ((-(110 + len(nm))) % 4)

    gz = gzip.compress(bytes(cpio), compresslevel=9, mtime=0)
    stock = parse_android(pathlib.Path(a.header_from).read_bytes())
    header = bytearray(stock["header"])
    struct.pack_into("<I", header, 16, len(gz))  # ramdisk_size field
    img = bytes(header[:stock["page"]]) + gz
    if len(img) > a.partition_size:
        raise SystemExit(f"image {len(img)} exceeds partition {a.partition_size}")
    img += b"\0" * (a.partition_size - len(img))
    outp = pathlib.Path(a.out)
    outp.parent.mkdir(parents=True, exist_ok=True)
    outp.write_bytes(img)

    report = dict(root=str(root), header_from=a.header_from,
                  page=stock["page"], gz_size=len(gz), cpio_size=len(cpio),
                  image_size=len(img), partition_size=a.partition_size,
                  image_sha256=hashlib.sha256(img).hexdigest(),
                  entries=[e[0] for e in entries])
    # self-validate
    blob = img
    fields = struct.unpack_from("<10I", blob, 8)
    assert blob[:8] == b"ANDROID!"
    assert fields[2] == len(gz), (fields[2], len(gz))
    back = gzip.decompress(blob[stock["page"]:stock["page"] + fields[2]])
    assert back == bytes(cpio)
    print(json.dumps(report, indent=2))
    if a.report:
        pathlib.Path(a.report).write_text(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
