#!/usr/bin/env python3
"""Extract an ANDROID! image's ramdisk payload to cpio listing with modes/symlinks."""
import sys, gzip, struct, pathlib

def main(path, outdir=None, extract=False):
    b = pathlib.Path(path).read_bytes()
    assert b[:8] == b'ANDROID!', 'not ANDROID! image'
    ksize, kaddr, rsize, raddr, ssize, saddr, taddr, page, ver, osver = struct.unpack_from('<10I', b, 8)
    start = page + ((ksize + page - 1)//page)*page
    payload = b[start:start+rsize]
    print(f'file={path} page={page} hdrver={ver} ksize={ksize} rsize={rsize} payload_start={start} payload_len={len(payload)}')
    data = gzip.decompress(payload) if payload[:2] == b'\x1f\x8b' else payload
    print(f'decompressed={len(data)}')
    pos = 0
    n = 0
    if outdir:
        pathlib.Path(outdir).mkdir(parents=True, exist_ok=True)
    while True:
        if data[pos:pos+6] not in (b'070701', b'070702'):
            print('bad magic at', pos, data[pos:pos+16]); break
        h = [int(data[pos+6+i*8:pos+14+i*8], 16) for i in range(13)]
        ino, mode, uid, gid, nlink, mtime, size, devmaj, devmin, rdevmaj, rdevmin, namesize, check = h
        name = data[pos+110:pos+110+namesize-1].decode('utf-8', 'replace')
        doff = (pos+110+namesize+3)//4*4
        if name == 'TRAILER!!!':
            print('TRAILER at', pos, 'end', (doff+3)//4*4); break
        ftype = mode & 0o170000
        typ = {0o100000:'f', 0o040000:'d', 0o120000:'l', 0o160000:'c', 0o060000:'b', 0o020000:'c', 0o140000:'s', 0o010000:'p'}.get(ftype, oct(ftype))
        extra = ''
        if ftype == 0o120000:
            extra = ' -> ' + data[doff:doff+size].decode('utf-8', 'replace')
        print(f'{typ} {mode & 0o7777:04o} {uid}:{gid} {size:>10} {name}{extra}')
        if extract and outdir and ftype == 0o100000:
            p = pathlib.Path(outdir)/name.lstrip('/')
            p.parent.mkdir(parents=True, exist_ok=True)
            p.write_bytes(data[doff:doff+size])
        n += 1
        pos = (doff+size+3)//4*4
    print('entries=', n)

if __name__ == '__main__':
    extract = '--extract' in sys.argv
    args = [a for a in sys.argv[1:] if a != '--extract']
    main(args[0], args[1] if len(args) > 1 else None, extract)
