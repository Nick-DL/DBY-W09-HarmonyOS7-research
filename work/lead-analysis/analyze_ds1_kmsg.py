#!/usr/bin/env python3
"""Check ds1 kernel log for panic/oops/watchdog around the reset."""
import pathlib, re
OUT = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds1")
b = (OUT / "h7-kmsg-ds.txt").read_bytes().replace(b"\x00", b"\n").decode('utf-8', 'replace')
lines = [l.rstrip() for l in b.splitlines() if l.strip()]
print(f"lines={len(lines)}")
pat = re.compile(r"(panic|Kernel panic|BUG|Oops|Unable to handle|Call trace|WATCHDOG|watchdog|bark|snarl|hung|blocked|SELinux|avc:|denied|init:|reboot|reset|binder|hmdfs|param)", re.I)
hits = [(i, l) for i, l in enumerate(lines) if pat.search(l)]
print(f"hits={len(hits)}")
for i, l in hits[-120:]:
    print(f"{i:6d}: {l[:260]}")
print("=== TAIL 40 ===")
for l in lines[-40:]:
    print(l[:260])
