#!/usr/bin/env python3
"""ds51: did merged-path cfg overrides take effect? (watchdog_service gone? no reset?)"""
import pathlib, re, sys
base = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds51")
k = base / "h7-kmsg-ds.txt"
for f in [k, base / "h7-snap-ds.txt"]:
    if not f.exists():
        print("MISSING:", f)
print("=== kmsg ===")
if k.exists():
    b = k.read_bytes().replace(b"\x00", b"\n").decode("latin1", "replace")
    ls = [l for l in b.splitlines() if l.strip()]
    def ts(l):
        m = re.match(r"\d+,\d+,(\d+),", l)
        return int(m.group(1)) / 1e6 if m else -1
    print("lines:", len(ls), "last_ts:", ts(ls[-1]))
    print("bark:", sum(1 for l in ls if "wdog-bark" in l),
          "snarl:", sum(1 for l in ls if "wdog-snarl" in l),
          "bite:", sum(1 for l in ls if "bite" in l.lower()))
    print("ServiceStart lines:", sum(1 for l in ls if "ServiceStart" in l))
    print("SAMGR lines:", sum(1 for l in ls if "SAMGR" in l))
    print("-- last 12 --")
    for l in ls[-12:]:
        print(f"{ts(l):8.2f} {l[l.find(']')+1:][:170]}")
    print("-- H7 lines after 12s (non-kickdog) --")
    n = 0
    for l in ls:
        t = ts(l)
        if t < 12 or "kickdog" in l or "[pid=" not in l:
            continue
        print(f"{ts(l):8.2f} {l[l.find('[pid='):][:190]}")
        n += 1
        if n >= 40:
            break
print("\n=== children ===")
sp = base / "h7-snap-ds.txt"
if sp.exists():
    s = sp.read_bytes().replace(b"\x00", b"").decode("latin1", "replace")
    coms = sorted(set(re.findall(r"CH \d+ comm=([A-Za-z_0-9.\-]+)", s)))
    print(coms)
    print("watchdog_servic present:", any("watchdog" in c for c in coms))
