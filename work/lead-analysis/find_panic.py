#!/usr/bin/env python3
"""Find panic / fatal traces near the end of the C5 kmsg capture."""
import sys, pathlib, re
p = pathlib.Path(sys.argv[1])
lines = p.read_text('utf-8', 'replace').splitlines()
print(f"total lines {len(lines)}")
pat = re.compile(r'(panic|Kernel panic|BUG:|Oops|Unable to handle|Call trace|Internal error|Watchdog|watchdog bark|reboot|init_early|:init\]|\[1:init|avc:|SELinux|segfault|SIGSEGV|abort|Unable to mount|startup|startup_failed|fstab|hdf|param|samgr|hilog)', re.I)
hits = [(i, l) for i, l in enumerate(lines) if pat.search(l)]
print(f"hits {len(hits)}")
for i, l in hits[-120:]:
    print(f"{i:6d}: {l[:230]}")
print("=== TAIL 60 ===")
for l in lines[-60:]:
    print(l[:230])
