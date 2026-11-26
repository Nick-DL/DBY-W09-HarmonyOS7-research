#!/usr/bin/env python3
"""List real /dev node opens (excluding /devices) and their timing in ds17 trace."""
import pathlib, re, collections
p = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds17/h7hook.log")
txt = p.read_bytes().replace(b"\x00", b"\n").decode("latin1", "replace")
pat = re.compile(r"\[(\d+)\.(\d+) p(\d+) t(\d+)\] (OPEN_OK|OPEN_FAIL|OPENAT_OK|OPENAT_FAIL) (\S+)")
cnt = collections.Counter(); lastt = {}
for m in pat.finditer(txt):
    ts = int(m.group(1)) + int(m.group(2)) / 1000.0
    kind = m.group(5); path = m.group(6)
    if not re.match(r"/dev/[a-z]", path):
        continue
    key = f"{kind} {path}"
    cnt[key] += 1; lastt[key] = max(lastt.get(key, 0), ts)
print(f"unique /dev opens: {len(cnt)}")
for k in sorted(cnt, key=lambda x: lastt[x]):
    print(f"{lastt[k]:7.2f}s x{cnt[k]:4d} {k}")
