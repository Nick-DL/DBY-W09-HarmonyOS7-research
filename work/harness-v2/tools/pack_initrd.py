#!/usr/bin/env python3
"""Pack a directory tree into a cpio newc initramfs (self-contained copy for harness-v2).

Usage: pack_initrd.py <root-dir> <out.cpio>
The logic is the same as work/boot-image/pack_initrd.py (read-only reference);
this copy keeps harness-v2 self-contained.
"""
import os
import pathlib
import stat
import sys

CPIO_MAGIC = b"070701"


def main() -> int:
    root = pathlib.Path(sys.argv[1])
    out_path = pathlib.Path(sys.argv[2])
    items = []
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames.sort()
        filenames.sort()
        dp = pathlib.Path(dirpath)
        rel_dir = dp.relative_to(root)
        items.append(("dir", rel_dir))
        for fn in filenames:
            items.append(("file", dp.joinpath(fn).relative_to(root)))
    dirs = [i for i in items if i[0] == "dir"]
    dirs.sort(key=lambda t: (len(t[1].parts), str(t[1])))
    files = sorted([i for i in items if i[0] == "file"], key=lambda t: (len(t[1].parts), str(t[1])))
    ordered = dirs + files
    buf = bytearray()
    ino = 1
    for kind, rel in ordered:
        full = root / rel if str(rel) != "." else root
        name = "/" if str(rel) == "." else "/" + str(rel).replace("\\", "/")
        st = full.lstat()
        if stat.S_ISLNK(st.st_mode):
            data = os.readlink(full).encode()
            mode = stat.S_IFLNK | 0o777
        elif stat.S_ISDIR(st.st_mode):
            data = b""
            mode = stat.S_IFDIR | (st.st_mode & 0o7777)
        elif stat.S_ISREG(st.st_mode):
            data = full.read_bytes()
            mode = stat.S_IFREG | (st.st_mode & 0o7777)
        else:
            continue
        nm = name.encode() + b"\0"
        hdr = (CPIO_MAGIC + b"%08X" % ino + b"%08X" % mode + b"%08X" % 0 + b"%08X" % 0 +
               b"%08X" % 1 + b"%08X" % 0 + b"%08X" % len(data) + b"%08X" % 0 + b"%08X" % 0 +
               b"%08X" % 0 + b"%08X" % 0 + b"%08X" % len(nm) + b"%08X" % 0)
        buf += hdr + nm
        buf += b"\0" * ((-(110 + len(nm))) % 4)
        buf += data
        buf += b"\0" * ((-len(data)) % 4)
        ino += 1
    nm = b"TRAILER!!!\0"
    hdr = (CPIO_MAGIC + b"%08X" % 0 + b"%08X" % 0 + b"%08X" % 0 + b"%08X" % 0 +
           b"%08X" % 1 + b"%08X" % 0 + b"%08X" % 0 + b"%08X" % 0 + b"%08X" % 0 +
           b"%08X" % 0 + b"%08X" % 0 + b"%08X" % len(nm) + b"%08X" % 0)
    buf += hdr + nm
    buf += b"\0" * ((-(110 + len(nm))) % 4)
    out_path.write_bytes(bytes(buf))
    n_files = sum(1 for k, _ in ordered if k == "file")
    print("packed %d entries (%d files) -> %s (%d bytes)" % (len(ordered), n_files, out_path, len(buf)))
    return 0


if __name__ == '__main__':
    sys.exit(main())
