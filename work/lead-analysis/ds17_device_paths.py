#!/usr/bin/env python3
"""List all unique device paths opened in the ds17 trace, with counts and last time."""
import pathlib, re, collections
p = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds17/h7hook.log")
txt = p.read_bytes().replace(b"\x00", b"\n").decode("latin1", "replace")
pat = re.compile(r"\[(\d+)\.(\d+) p(\d+) t(\d+)\] (OPEN_OK|OPEN_FAIL|OPENAT_OK|OPENAT_FAIL|IOCTL|WRITE) (.*)")
cnt = collections.Counter()
lastt = {}
for m in pat.finditer(txt):
    ts = int(m.group(1)) + int(m.group(2)) / 1000.0
    kind = m.group(5)
    rest = m.group(6).strip()
    if kind in ("OPEN_OK", "OPEN_FAIL", "OPENAT_OK", "OPENAT_FAIL"):
        path = rest.split()[0] if rest else "?"
        key = f"{kind} {path}"
        cnt[key] += 1
        lastt[key] = max(lastt.get(key, 0), ts)
    elif kind == "WRITE":
        path = rest.split("=")[0].strip()
        key = f"WRITE {path}"
        cnt[key] += 1
        lastt[key] = max(lastt.get(key, 0), ts)

print("=== /dev/* and /dev-ish opens ===")
for k in sorted(cnt, key=lambda x: lastt[x]):
    if "/dev" in k or "rpmb" in k.lower() or "nve" in k.lower():
        print(f"{lastt[k]:7.2f}s x{cnt[k]:4d} {k[:150]}")
print()
print("=== all //proc/sys and /sys opens with last time ===")
for k in sorted(cnt, key=lambda x: lastt[x]):
    if k.startswith(("OPEN_OK /proc/sys", "OPEN_FAIL /proc/sys", "OPEN_OK /sys", "WRITE /sys")):
        print(f"{lastt[k]:7.2f}s x{cnt[k]:4d} {k[:150]}")
