#!/usr/bin/env python3
"""Extract H7 init timeline from ds16 kernel log (it ran 180 s)."""
import pathlib, re
p = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds16/h7-kmsg-ds.txt")
b = p.read_bytes().replace(b"\x00", b"\n").decode("latin1", "replace")
lines = [l for l in b.splitlines() if l.strip()]
print("total lines", len(lines))

def ts(l):
    m = re.match(r"\d+,\d+,(\d+),", l)
    return int(m.group(1)) if m else -1

print("=== H7 init (pid=1 [Init]) messages, first 120 ===")
init = [l for l in lines if "pid=1" in l and ("[Init]" in l or "Init]" in l)]
print("count", len(init))
for l in init[:120]:
    print(f"{ts(l)/1e6:8.2f}s {l[l.find('[pid=1]'):][:220]}")
print()
print("=== any dev/bootfail/boot_partition/watchdog mentions by init ===")
for l in init:
    if re.search(r"boot|watch|kick|power|reset|param", l, re.I):
        print(f"{ts(l)/1e6:8.2f}s {l[l.find('['):][:240]}")
