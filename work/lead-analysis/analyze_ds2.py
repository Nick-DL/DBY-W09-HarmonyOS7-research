#!/usr/bin/env python3
"""Deep analysis of ds2 artifacts."""
import pathlib, re
OUT = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds2")

print("=== misc region raw (offset 32..1600) ===")
b = (OUT / "misc-region.bin").read_bytes()
seg = b[32:1600]
print(repr(seg[:800]))
print("--- lines:")
for m in re.finditer(rb"[ -~]{1,200}", seg):
    print("   ", m.group().decode())

print("\n=== h7-ds.log structure ===")
d = (OUT / "h7-ds.log").read_bytes()
print("size", len(d), "nulls", d.count(0), "CR", d.count(b"\r"))
# Split on NUL and newlines
parts = re.split(rb"[\x00\r\n]+", d)
runs = [p.decode('utf-8', 'replace') for p in parts if len(p) >= 4]
print("parts", len(runs))
pat = re.compile(r"(stub|hilog|bootfail|second-stage|CHROOT|PROCS|startup|ExecReboot|reboot|panic|failed|Failed|error|Error|service|Service)", re.I)
hits = [r for r in runs if pat.search(r)]
print("hits", len(hits))
for r in hits[:120]:
    print("  ", r[:240])
print("=== last 30 parts ===")
for r in runs[-30:]:
    print("  ", r[:240])
