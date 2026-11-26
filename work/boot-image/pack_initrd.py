#!/usr/bin/env python3
"""Pack a directory tree into a cpio newc initramfs, preserving dirs/files/symlinks.

Usage: pack_initrd.py <root-dir> <out.cpio>
"""
import os, pathlib, stat, sys

CPIO_MAGIC = b"070701"


def main():
    root = pathlib.Path(sys.argv[1])
    out_path = pathlib.Path(sys.argv[2])

    items = []
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames.sort(); filenames.sort()
        dp = pathlib.Path(dirpath)
        rel_dir = dp.relative_to(root)
        items.append(("dir", rel_dir))
        for fn in filenames:
            fp = dp / fn
            items.append(("file", fp.relative_to(root)))
    # dirs first (root then by depth), then files by path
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
            rdev = (0, 0)
        elif stat.S_ISDIR(st.st_mode):
            data = b""
            mode = stat.S_IFDIR | (st.st_mode & 0o7777)
            rdev = (0, 0)
        elif stat.S_ISREG(st.st_mode):
            data = full.read_bytes()
            mode = stat.S_IFREG | (st.st_mode & 0o7777)
            rdev = (0, 0)
        else:
            continue
        nm = name.encode() + b"\0"
        hdr = (CPIO_MAGIC + b"%08X" % ino + b"%08X" % mode + b"%08X" % 0 + b"%08X" % 0 +
               b"%08X" % 1 + b"%08X" % 0 + b"%08X" % len(data) + b"%08X" % 0 + b"%08X" % 0 +
               b"%08X" % rdev[0] + b"%08X" % rdev[1] + b"%08X" % len(nm) + b"%08X" % 0)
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
    print(f"packed {len(ordered)} entries ({n_files} files) -> {out_path} ({len(buf)} bytes)")


if __name__ == "__main__":
    main()
