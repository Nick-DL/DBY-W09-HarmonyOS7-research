#!/usr/bin/env python3
"""Decode H7 round reports / status files that may be GBK or UTF-8-mojibake, and dump key excerpts."""
import sys, os

def load_text(path):
    data = open(path, "rb").read()
    for enc in ("utf-8", "gb18030", "utf-16"):
        try:
            t = data.decode(enc)
            return enc, t
        except Exception:
            continue
    return "latin1", data.decode("latin1", "replace")

def main():
    paths = sys.argv[1:]
    for p in paths:
        if not os.path.exists(p):
            print("MISSING:", p); continue
        enc, t = load_text(p)
        print("=" * 100)
        print(f"FILE: {p}  (size={os.path.getsize(p)}, decoded={enc})")
        print("=" * 100)
        print(t[:6000])
        print()

if __name__ == "__main__":
    main()
