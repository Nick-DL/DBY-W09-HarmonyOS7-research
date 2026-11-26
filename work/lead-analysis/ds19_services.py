#!/usr/bin/env python3
"""ds19: H7 userspace kmsg timeline after 40s + service-name mentions."""
import pathlib, re, collections
p = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds19/h7-kmsg-ds.txt")
b = p.read_bytes().replace(b"\x00", b"\n").decode("latin1", "replace")
lines = [l for l in b.splitlines() if l.strip()]
def ts(l):
    m = re.match(r"\d+,\d+,(\d+),", l)
    return int(m.group(1)) / 1e6 if m else -1
print("lines", len(lines), "last ts", ts(lines[-1]))
h7 = [l for l in lines if "[pid=" in l]
print("H7 userspace kmsg lines:", len(h7))
print("last 40 H7 messages:")
for l in h7[-40:]:
    i = l.find("[pid=")
    print(f"{ts(l):8.1f}s {l[i:i+180]}")
print()
names = ["samgr", "foundation", "render_service", "hilogd", "bootanimation",
         "hdf_devmgr", "appspawn", "storage", "media", "audio", "wms", "ui"]
c = collections.Counter()
for l in h7:
    for n in names:
        if n in l:
            c[n] += 1
print("service name mentions:", dict(c))
