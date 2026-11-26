#!/usr/bin/env python3
import pathlib, re
base = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs")
# ds58 children
sp = base / "candidate-h7-ds58" / "h7-snap-ds.txt"
s = sp.read_bytes().replace(b"\x00", b"").decode("latin1", "replace")
coms = sorted(set(re.findall(r"CH \d+ comm=([A-Za-z_0-9.\-]+)", s)))
print("ds58 children:", coms)
# ds58 H7 lines
def h7lines(path):
    b = pathlib.Path(path).read_bytes().replace(b"\x00", b"\n").decode("latin1", "replace")
    ls = [l for l in b.splitlines() if "[pid=" in l]
    out = []
    for l in ls:
        m = re.match(r"\d+,\d+,(\d+),", l)
        t = int(m.group(1)) / 1e6 if m else -1
        out.append((t, l))
    return out
for tag, path in [("ds58", base / "candidate-h7-ds58" / "h7-kmsg-ds.txt"),
                  ("ds43", base / "candidate-h7-ds43" / "43kmsg.txt")]:
    print(f"\n=== {tag} H7 lines after 10s ===")
    for t, l in h7lines(path):
        if t < 10:
            continue
        i = l.find("[pid=")
        print(f"{t:7.2f} {l[i:][:180]}")
