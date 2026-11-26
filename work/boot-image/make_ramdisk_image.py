#!/usr/bin/env python3
"""Build the bringup-0 `ramdisk` partition image for DBY-W09.

Takes the stock HarmonyOS 4.3 ramdisk.img (ANDROID! header v0, page=2048,
gzip cpio content with /init = stock Android init), and produces a replacement
2 MiB image where:
  - /aninit  = the original stock init (fallback to normal boot)
  - /init    = our static shim binary (mounts /data, runs stage2, falls back)

The ANDROID! header is copied verbatim from the stock image, only
ramdisk_size is updated. Output is padded to exactly the partition size
(2,097,152 bytes) so it can be written either by fastboot or raw EDL.

Usage:
  python3 make_ramdisk_image.py \
      --stock /path/ramdisk.img \
      --shim /path/shim \
      --out /path/bringup0-ramdisk.img
"""
import argparse, gzip, hashlib, io, json, pathlib, struct, sys

CPIO_MAGIC = b"070701"
HEADER_PAGE = 2048


def parse_android_image(blob: bytes):
    assert blob[:8] == b"ANDROID!", "not an ANDROID! image"
    fields = struct.unpack_from("<10I", blob, 8)
    (kernel_size, kernel_addr, ramdisk_size, ramdisk_addr,
     second_size, second_addr, tags_addr, page_size, header_version, os_version) = fields
    if kernel_size:
        raise SystemExit("expected kernel_size==0 for the ramdisk partition image")
    start = page_size + ((kernel_size + page_size - 1) // page_size) * page_size
    payload = blob[start:start + ramdisk_size]
    if len(payload) != ramdisk_size:
        raise SystemExit(f"payload truncated: {len(payload)} != {ramdisk_size}")
    return dict(fields=fields, page_size=page_size, header_version=header_version,
                ramdisk_size=ramdisk_size, payload=payload, header=blob[:page_size])


def parse_cpio(data: bytes):
    """Return list of dicts: name, mode, uid, gid, nlink, mtime, data, rdev."""
    entries = []
    pos = 0
    while True:
        if data[pos:pos + 6] != CPIO_MAGIC:
            raise SystemExit(f"bad cpio magic at {pos}: {data[pos:pos+16]!r}")
        f = [int(data[pos + 6 + i * 8: pos + 14 + i * 8], 16) for i in range(13)]
        ino, mode, uid, gid, nlink, mtime, size, dmaj, dmin, rmaj, rmin, namesize, _chk = f
        name = data[pos + 110:pos + 110 + namesize - 1].decode()
        doff = (pos + 110 + namesize + 3) // 4 * 4
        body = data[doff:doff + size]
        pos = (doff + size + 3) // 4 * 4
        if name == "TRAILER!!!":
            break
        entries.append(dict(name=name, mode=mode, uid=uid, gid=gid, nlink=nlink,
                            mtime=mtime, data=body, rdev=(rmaj, rmin)))
    return entries


def build_cpio(entries):
    out = io.BytesIO()
    for ino, e in enumerate(entries, start=1):
        name = e["name"]
        nm = name.encode() + b"\0"
        rmaj, rmin = e.get("rdev", (0, 0))
        hdr = (CPIO_MAGIC +
               b"%08X" % ino +
               b"%08X" % e["mode"] +
               b"%08X" % e["uid"] +
               b"%08X" % e["gid"] +
               b"%08X" % e["nlink"] +
               b"%08X" % e["mtime"] +
               b"%08X" % len(e["data"]) +
               b"%08X" % 0 + b"%08X" % 0 +
               b"%08X" % rmaj + b"%08X" % rmin +
               b"%08X" % len(nm) +
               b"%08X" % 0)
        out.write(hdr)
        out.write(nm)
        out.write(b"\0" * ((-(110 + len(nm))) % 4))
        out.write(e["data"])
        out.write(b"\0" * ((-len(e["data"])) % 4))
    trailer = b"TRAILER!!!\0"
    hdr = (CPIO_MAGIC + b"0" * 8 * 13)
    # build trailer properly
    hdr = (CPIO_MAGIC + b"%08X" % 0 + b"%08X" % 0 + b"%08X" % 0 + b"%08X" % 0 +
           b"%08X" % 1 + b"%08X" % 0 + b"%08X" % 0 + b"%08X" % 0 + b"%08X" % 0 +
           b"%08X" % 0 + b"%08X" % 0 + b"%08X" % len(trailer) + b"%08X" % 0)
    out.write(hdr)
    out.write(trailer)
    out.write(b"\0" * ((-(110 + len(trailer))) % 4))
    return out.getvalue()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--stock", required=True)
    ap.add_argument("--shim", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--report", default=None)
    args = ap.parse_args()

    stock_blob = pathlib.Path(args.stock).read_bytes()
    img = parse_android_image(stock_blob)
    payload = img["payload"]
    decompressed = gzip.decompress(payload) if payload[:2] == b"\x1f\x8b" else payload
    entries = parse_cpio(decompressed)

    shim = pathlib.Path(args.shim).read_bytes()
    out_entries = []
    original_init_hash = None
    saw_init = False
    for e in entries:
        if e["name"] == "init":
            saw_init = True
            original_init_hash = hashlib.sha256(e["data"]).hexdigest()
            out_entries.append(dict(e, name="aninit"))
        else:
            out_entries.append(e)
    if not saw_init:
        raise SystemExit("stock ramdisk has no /init")
    out_entries.append(dict(name="init", mode=0o100750, uid=0, gid=0, nlink=1,
                            mtime=0, data=shim, rdev=(0, 0)))

    new_cpio = build_cpio(out_entries)
    gz = gzip.compress(new_cpio, compresslevel=9, mtime=0)
    # make deterministic-ish
    new_payload = gz

    header = bytearray(img["header"])
    struct.pack_into("<I", header, 16, len(new_payload))  # ramdisk_size
    if len(new_payload) > img["page_size"] * 1:
        pass
    out = bytes(header[:img["page_size"]]) + new_payload
    partition_size = 2 * 1024 * 1024
    if len(out) > partition_size:
        raise SystemExit(f"image too large: {len(out)} > {partition_size}")
    out = out + b"\0" * (partition_size - len(out))

    outp = pathlib.Path(args.out)
    outp.parent.mkdir(parents=True, exist_ok=True)
    outp.write_bytes(out)

    report = dict(
        stock=args.stock,
        stock_sha256=hashlib.sha256(stock_blob).hexdigest(),
        stock_init_sha256=original_init_hash,
        shim=args.shim,
        shim_size=len(shim),
        shim_sha256=hashlib.sha256(shim).hexdigest(),
        cpio_size=len(new_cpio),
        gz_size=len(new_payload),
        image_size=len(out),
        image_sha256=hashlib.sha256(out).hexdigest(),
        entries=[e["name"] for e in out_entries],
        header_words=list(img["fields"]),
    )
    print(json.dumps(report, indent=2, ensure_ascii=False))
    if args.report:
        pathlib.Path(args.report).write_text(json.dumps(report, indent=2, ensure_ascii=False))


if __name__ == "__main__":
    main()
