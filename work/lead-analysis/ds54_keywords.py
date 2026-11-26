#!/usr/bin/env python3
import pathlib, re
p = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds54/h7-kmsg-ds.txt")
b = p.read_bytes().replace(b"\x00", b"\n").decode("latin1", "replace")
ls = [l for l in b.splitlines() if l.strip()]
def ts(l):
    m = re.match(r"\d+,\d+,(\d+),", l)
    return int(m.group(1)) / 1e6 if m else -1
print("lines:", len(ls), "last:", ts(ls[-1]))
pats = ["hungtask", "zrhung", "blocked", "UserList", "watchdog", "wdog", "shutdown_wdt",
        "power_watchdog", "panic", "reboot", "bootfail", "hwboot"]
for pat in pats:
    hits = [l for l in ls if pat.lower() in l.lower()]
    print(f"== {pat}: {len(hits)}")
    for l in hits[-6:]:
        print(f"   {ts(l):7.2f} {l[l.find(']')+1:][:170]}")
