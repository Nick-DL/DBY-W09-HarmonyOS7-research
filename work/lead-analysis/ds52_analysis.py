#!/usr/bin/env python3
"""ds52: did the reboot() trap catch the resetter?"""
import pathlib, re
b = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds52/h7-kmsg-ds.txt").read_bytes().replace(b"\x00", b"\n").decode("latin1", "replace")
ls = [l for l in b.splitlines() if l.strip()]
def ts(l):
    m = re.match(r"\d+,\d+,(\d+),", l)
    return int(m.group(1)) / 1e6 if m else -1
print("lines:", len(ls), "last_ts:", ts(ls[-1]))
print("H7REBOOT count:", sum(1 for l in ls if "H7REBOOT" in l))
for l in ls:
    if "H7REBOOT" in l:
        print("  ", l[:220])
print("bark:", sum(1 for l in ls if "wdog-bark" in l), "bite:", sum(1 for l in ls if "bite" in l.lower()))
print("-- last 8 lines --")
for l in ls[-8:]:
    print(f"{ts(l):8.2f} {l[l.find(']')+1:][:180]}")
print("-- H7 init lines after 10s --")
n = 0
for l in ls:
    t = ts(l)
    if t < 10 or "[pid=" not in l or "kickdog" in l:
        continue
    print(f"{ts(l):8.2f} {l[l.find('[pid='):][:190]}")
    n += 1
    if n >= 30:
        break
