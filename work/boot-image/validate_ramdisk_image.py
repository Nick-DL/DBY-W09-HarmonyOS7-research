#!/usr/bin/env python3
"""Validate a rebuilt `ramdisk` partition image against expectations.

Checks:
  * file is exactly 2 MiB, starts with ANDROID! header v0/page 2048
  * header ramdisk_size matches gzip payload
  * gzip decompresses, cpio parses, /init and /aninit exist
  * /init sha256 == expected shim, /aninit sha256 == expected stock init
  * prints entry table
"""
import argparse, gzip, hashlib, pathlib, struct, sys


def parse_cpio(data):
    entries = []
    pos = 0
    while True:
        if data[pos:pos + 6] != b"070701":
            raise SystemExit(f"bad cpio magic at {pos}")
        f = [int(data[pos + 6 + i * 8: pos + 14 + i * 8], 16) for i in range(13)]
        ino, mode, uid, gid, nlink, mtime, size, dmaj, dmin, rmaj, rmin, namesize, _c = f
        name = data[pos + 110:pos + 110 + namesize - 1].decode()
        doff = (pos + 110 + namesize + 3) // 4 * 4
        body = data[doff:doff + size]
        pos = (doff + size + 3) // 4 * 4
        if name == "TRAILER!!!":
            break
        entries.append((name, mode, uid, gid, size, body))
    return entries


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("image")
    ap.add_argument("--expect-aninit-sha", default=None)
    ap.add_argument("--expect-init-sha", default=None)
    a = ap.parse_args()
    blob = pathlib.Path(a.image).read_bytes()
    errors = []
    if len(blob) != 2 * 1024 * 1024:
        errors.append(f"size {len(blob)} != 2097152")
    if blob[:8] != b"ANDROID!":
        errors.append("missing ANDROID! magic")
    fields = struct.unpack_from("<10I", blob, 8)
    ksize, kaddr, rsize, raddr, ssize, saddr, taddr, page, ver, osver = fields
    print(f"header: kernel_size={ksize} kaddr={kaddr:#x} ramdisk_size={rsize} raddr={raddr:#x} "
          f"second={ssize} tags={taddr:#x} page={page} hdrver={ver} osver={osver:#x}")
    if page != 2048 or ver != 0 or ksize != 0:
        errors.append("unexpected header layout")
    payload = blob[page:page + rsize]
    if len(payload) != rsize:
        errors.append("payload truncated")
    try:
        data = gzip.decompress(payload)
        print(f"gzip ok: {len(payload)} -> {len(data)}")
    except Exception as e:  # noqa: BLE001
        raise SystemExit(f"gzip decompress failed: {e}")
    entries = parse_cpio(data)
    print(f"cpio entries: {len(entries)}")
    hdrs = {}
    for name, mode, uid, gid, size, body in entries:
        print(f"  {oct(mode)} {uid}:{gid} {size:>10} /{name}")
        if name in ("init", "aninit"):
            hdrs[name] = hashlib.sha256(body).hexdigest()
    for need in ("init", "aninit"):
        if need not in hdrs:
            errors.append(f"missing /{need}")
    if a.expect_init_sha:
        if hdrs.get("init") != a.expect_init_sha:
            errors.append(f"/init sha {hdrs.get('init')} != {a.expect_init_sha}")
        else:
            print("verify /init sha256 OK")
    if a.expect_aninit_sha:
        if hdrs.get("aninit") != a.expect_aninit_sha:
            errors.append(f"/aninit sha {hdrs.get('aninit')} != {a.expect_aninit_sha}")
        else:
            print("verify /aninit sha256 OK")
    if errors:
        print("VALIDATION FAILED:")
        for e in errors:
            print("  -", e)
        sys.exit(1)
    print("VALIDATION PASSED")


if __name__ == "__main__":
    main()
