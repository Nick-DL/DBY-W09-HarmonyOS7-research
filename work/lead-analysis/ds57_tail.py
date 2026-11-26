#!/usr/bin/env python3
import pathlib, re
p = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds57/h7-kmsg-ds.txt")
b = p.read_bytes().replace(b"\x00", b"\n").decode("latin1", "replace")
ls = [l for l in b.splitlines() if l.strip()]
def ts(l):
    m = re.match(r"\d+,\d+,(\d+),", l)
    return int(m.group(1)) / 1e6 if m else -1
print("lines:", len(ls), "last_ts:", ts(ls[-1]))
print("=== last 18 lines ===")
for l in ls[-18:]:
    i = l.find("]")
    print(f"{ts(l):8.2f} {l[i+1:][:180]}")
print("=== panic/reboot keywords ===")
for pat in ["panic", "Kernel panic", "reboot", "SysRq", "BUG:", "Oops", "watchdog", "wdog", "bite"]:
    hits = [l for l in ls if pat.lower() in l.lower()]
    print(f"  {pat}: {len(hits)}")
    for l in hits[-3:]:
        print(f"     {ts(l):7.2f} {l[l.find(']')+1:][:150]}")
