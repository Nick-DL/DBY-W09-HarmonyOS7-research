#!/usr/bin/env python3
"""Clean and summarise candidate-h7-c5 evidence (NUL-padded logs)."""
import os, re

SRC = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-c5"
OUT = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/evidence/candidate-c5"
os.makedirs(OUT, exist_ok=True)

def clean(path):
    data = open(path, "rb").read()
    nul = data.count(b"\x00")
    txt = data.replace(b"\x00", b"\n").decode("utf-8", "replace")
    lines = [l.rstrip() for l in txt.splitlines()]
    lines = [l for l in lines if l.strip()]
    return data, nul, lines

for name in ("device-firststage.log", "device-kmsg3.txt", "device-snap3.txt", "hashes.txt"):
    p = os.path.join(SRC, name)
    if not os.path.exists(p):
        print("MISSING", name); continue
    data, nul, lines = clean(p)
    out = os.path.join(OUT, name + ".clean.txt")
    open(out, "w", encoding="utf-8").write("\n".join(lines) + "\n")
    print(f"=== {name}: bytes={len(data)} nul={nul} printable_lines={len(lines)} -> {out}")

# interesting greps on kmsg
km = os.path.join(OUT, "device-kmsg3.txt.clean.txt")
if os.path.exists(km):
    lines = open(km, encoding="utf-8").read().splitlines()
    print(f"\n=== kmsg cleaned lines: {len(lines)}; first 25 ===")
    for l in lines[:25]:
        print(l[:200])
    print("\n=== kmsg last 80 ===")
    for l in lines[-80:]:
        print(l[:220])
    pats = ["startup_failed", "second stage", "bbox", "reboot", "watchdog", "panic", "init_early",
            "FATAL", "fatal", "param", "SELinux", "selinux", "Unable", "failed"]
    print("\n=== kmsg keyword hits ===")
    for pat in pats:
        hits = [(i + 1, l) for i, l in enumerate(lines) if pat.lower() in l.lower()]
        print(f"-- {pat}: {len(hits)} hits")
        for i, l in hits[:8]:
            print(f"   {i}: {l[:200]}")
