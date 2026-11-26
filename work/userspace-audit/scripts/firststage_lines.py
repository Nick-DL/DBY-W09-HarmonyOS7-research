#!/usr/bin/env python3
"""Extract init_early / first-stage related log lines from cleaned kmsg."""
import re
P = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/evidence/candidate-c5/device-kmsg3.txt.clean.txt"
lines = open(P, encoding="utf-8", errors="replace").read().splitlines()
pats = ["init_early", "init_firststage", "fstab", "hardware", "Start init", "ubevent", "ueventd",
        "binder", "access_token", "create /dev", "Create /dev", "mount", "Mount", "switch",
        "selinux", "param", "second stage", "hvb", "verity", "snapshot", "loop", "wait for file"]
out = []
for i, l in enumerate(lines):
    if "init_early" in l or "init_firststage" in l or "fstab" in l.lower() or "hardware" in l.lower():
        out.append(f"{i+1}: {l}")
print(f"=== first-stage related lines: {len(out)} ===")
for l in out:
    print(l[:250])
