#!/usr/bin/env python3
"""Find the second-stage init startup failure reason in the C8 log."""
import sys, pathlib, re
b = pathlib.Path(sys.argv[1]).read_bytes()
t = b.replace(b"\x00", b"\n").decode("utf-8", "replace")
lines = [l.rstrip() for l in t.split("\n")]
print("total lines", len(lines))

# 1) locate first HilogBase / second stage
idx_stage = next((i for i, l in enumerate(lines) if "Start init second stage" in l), None)
idx_hilog = next((i for i, l in enumerate(lines) if "HiLogBase" in l), None)
print("second-stage line:", idx_stage, "first HiLogBase line:", idx_hilog)
if idx_stage is not None and idx_hilog is not None and idx_hilog > idx_stage:
    print("=== lines between second-stage start and first HiLogBase (filtered) ===")
    for i in range(idx_stage, min(idx_hilog + 20, len(lines))):
        l = lines[i].strip()
        if l:
            print(f"{i}: {l[:300]}")

# 2) all startup_failed / fatal / error mentions from init
pat = re.compile(r"(startup_failed|\[startup|fatal|Fatal|ExecReboot|reboot system|cannot|Can't|failed|Failed|ERROR|Error)", re.I)
print("=== init-related fatal/error lines (last 120) ===")
hits = [(i, l.strip()) for i, l in enumerate(lines) if pat.search(l) and len(l.strip()) > 10]
for i, l in hits[-120:]:
    print(f"{i}: {l[:280]}")
