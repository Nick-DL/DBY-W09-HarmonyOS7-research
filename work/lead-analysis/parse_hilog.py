#!/usr/bin/env python3
"""Parse HiLog datagrams from our fake hilogInput capture.

Capture file format: b"[<len>]\n" + raw datagram (len bytes).
H7 HilogMsg header appears to be 32 bytes (2+2+7*4) before the tag.
"""
import pathlib, re, struct, sys

LEVELS = {0: "MIN", 1: "?", 2: "?", 3: "DEBUG", 4: "INFO", 5: "WARN", 6: "ERROR", 7: "FATAL"}
TYPES = {0: "APP", 1: "SYSTEM", 2: "CORE", 3: "INIT", 4: "SEC"}

def parse(path):
    data = pathlib.Path(path).read_bytes()
    i = 0
    n = len(data)
    out = []
    while i < n:
        if data[i] == 0x5B:  # '['
            j = data.find(b"]\n", i)
            if j < 0:
                break
            try:
                length = int(data[i + 1:j])
            except ValueError:
                i += 1
                continue
            frame = data[j + 2: j + 2 + length]
            i = j + 2 + length
            if len(frame) < 34:
                continue
            bits = struct.unpack_from("<H", frame, 2)[0]
            typ = (bits >> 3) & 0xF
            level = (bits >> 7) & 0x7
            taglen = (bits >> 10) & 0x3F
            vals = struct.unpack_from("<7I", frame, 4)
            tag = frame[32:32 + taglen].split(b"\x00")[0].decode("latin1", "replace")
            content = frame[32 + taglen:].split(b"\x00")[0].decode("latin1", "replace")
            out.append(dict(ts=vals[0], mono=vals[2], pid=vals[3], tid=vals[4],
                            domain=vals[5], type=typ, level=level, tag=tag, content=content))
        else:
            i += 1
    return out

def main():
    path = sys.argv[1]
    msgs = parse(path)
    print(f"parsed {len(msgs)} messages from {path}")
    filt = sys.argv[2] if len(sys.argv) > 2 else None
    shown = 0
    for m in msgs:
        t = m["mono"]
        line = f"{t:9d} [{TYPES.get(m['type'], m['type'])}/{LEVELS.get(m['level'], m['level'])}] pid={m['pid']:6d} tag={m['tag']:<10s} {m['content'][:200]}"
        if filt and filt.lower() not in line.lower():
            continue
        print(line)
        shown += 1
        if shown >= 200:
            break

if __name__ == "__main__":
    main()
