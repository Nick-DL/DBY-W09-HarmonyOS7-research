#!/usr/bin/env python3
"""Summarize the C4 kernel log capture: filter init/panic/mount related lines."""
import sys, pathlib, re
p = pathlib.Path(sys.argv[1])
raw = p.read_text('utf-8', 'replace').splitlines()
print(f"total lines: {len(raw)}")
kw = re.compile(r'(panic|Kernel panic|BUG|Oops|Call trace|init_early|init:|fstab|mount|erofs|EXT4|F2FS|startup|selinux|avc|denied|watchdog|reboot|H7PRE|OHOS|ohos|access_token|WaitFor|second stage|Trying|usb|hdc)', re.I)
hits = [(i, l) for i, l in enumerate(raw) if kw.search(l)]
print(f"keyword lines: {len(hits)}")
for i, l in hits[:250]:
    print(f"{i:6d}: {l[:250]}")
print("=== TAIL 40 ===")
for l in raw[-40:]:
    print(l[:250])
