#!/usr/bin/env python3
"""Show the chipset_init plugin commands right before the reset (ds17 kernel log)."""
import pathlib, re
p = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds17/h7-kmsg-ds.txt")
b = p.read_bytes().replace(b"\x00", b"\n").decode("latin1", "replace")
lines = [l for l in b.splitlines() if l.strip()]
print("lines", len(lines))
print("=== last 80 lines ===")
for l in lines[-80:]:
    print(l[:250])
print()
print("=== Exec cmd lines (last 80) ===")
cmds = [l for l in lines if "Exec cmd" in l or "PLUGIN" in l]
for l in cmds[-80:]:
    i = l.find("Exec cmd")
    print(l[:40], "|", l[i:i+220] if i >= 0 else l[:200])
