#!/usr/bin/env python3
import pathlib, re
p = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds62/k62.txt")
b = p.read_bytes().replace(b"\x00", b"\n").decode("latin1", "replace")
ls = [l for l in b.splitlines() if l.strip()]
pats = ["startup_failed", "param service", "parameter_service", "boot stage", "Executing hook",
        "boot job", "init finish", "parse config", "reboot", "panic", "SELINUX", "hiview"]
for pat in pats:
    hits = [l for l in ls if pat.lower() in l.lower()]
    print(f"== {pat}: {len(hits)}")
    for l in hits[:6]:
        print("   ", l[l.find(']') + 1:][:190])
