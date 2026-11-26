#!/usr/bin/env python3
"""Tiny HCB (HDF Configuration Binary) string-block extractor.

HCB is a binary serialised tree; we do not parse types, we rely on the NUL-separated
string pool layout: hostName <host> ... moduleName <lib> ... serviceName <svc>.
This walk groups strings by host blocks, which is usually enough to enumerate
which driver .so is preloaded for which HDF host.
"""
import sys, re

def strings_with_offsets(data, minlen=3):
    out = []
    i = 0
    n = len(data)
    while i < n:
        if 32 <= data[i] < 127:
            j = i
            while j < n and 32 <= data[j] < 127:
                j += 1
            if j - i >= minlen:
                out.append((i, data[i:j].decode("ascii", "replace")))
            i = j
        else:
            i += 1
    return out

def main(path):
    data = open(path, "rb").read()
    ss = strings_with_offsets(data)
    print(f"=== {path}: {len(data)} bytes, {len(ss)} strings ===")
    cur = None
    block = []
    for off, s in ss:
        if s == "hostName":
            if cur is not None:
                print(f"\n[HOST {cur}]")
                for b in block:
                    print("   ", b)
            cur = "?"
            block = []
        elif cur is None:
            continue
        elif ss  and s in ("moduleName", "serviceName", "deviceMatchAttr", "preload", "policy", "device_info", "match_attr", "hdf_manager", "hostName"):
            block.append(f"<{s}>")
        else:
            block.append(s)
    if cur is not None:
        print(f"\n[HOST {cur}]")
        for b in block:
            print("   ", b)

if __name__ == "__main__":
    main(sys.argv[1])
