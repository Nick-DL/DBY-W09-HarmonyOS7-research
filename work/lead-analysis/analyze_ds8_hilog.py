#!/usr/bin/env python3
"""Extract ordered printable runs from ds8 hilog.bin, focusing on Exec/cmd lines."""
import pathlib, re
OUT = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds8")
b = (OUT / "hilog.bin").read_bytes()
print("size", len(b))
runs = [m.group().decode("latin1") for m in re.finditer(rb"[\x20-\x7e\n\t]{4,}", b)]
print("runs", len(runs))
# Show all runs containing Exec/cmd/chown/wait/reboot/power
pat = re.compile(r"(Exec cmd|chown|wait |reboot|power|shutdown|write |echo |setprop|start |reset|PMIC|pmic|i2c|spmi)", re.I)
hits = [r for r in runs if pat.search(r)]
print("hits", len(hits))
for r in hits:
    print("  ", r.replace("\n", " | ")[:260])
