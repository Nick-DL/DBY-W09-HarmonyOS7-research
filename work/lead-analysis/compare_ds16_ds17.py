#!/usr/bin/env python3
"""Compare ds16 (no reset) vs ds17 (reset) H7-init/plugin kernel log around 20-50 s."""
import pathlib, re

def load(tag):
    if tag == "ds16":
        p = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds16/h7-kmsg-ds.txt")
    else:
        p = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds17/h7-kmsg-ds.txt")
    b = p.read_bytes().replace(b"\x00", b"\n").decode("latin1", "replace")
    return [l for l in b.splitlines() if l.strip()]

def ts(l):
    m = re.match(r"\d+,\d+,(\d+),", l)
    return int(m.group(1)) / 1e6 if m else -1

def interesting(l):
    return ("[1:init]" in l or "chipset_init" in l or "PLUGIN" in l or
            "hdf" in l.lower() or "kickdog" in l or "SELINUX" in l or "protect_lru" in l)

for tag in ["ds16", "ds17"]:
    lines = load(tag)
    print(f"########## {tag}: {len(lines)} lines")
    sel = [l for l in lines if 15 <= ts(l) <= 55 and interesting(l)]
    for l in sel[:60]:
        print(f"{ts(l):7.2f}s {l[l.find(']')+1:][:190]}")
    print("... (total", len(sel), ")")
    print()
