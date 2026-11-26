#!/usr/bin/env python3
"""Timeline of ds17 trace from 24 s onward: what did every process do last?"""
import pathlib, re, collections
p = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds17/h7hook.log")
lines = p.read_bytes().replace(b"\x00", b"\n").decode("latin1", "replace").splitlines()
pat = re.compile(r"\[(\d+)\.(\d+) p(\d+) t(\d+)\] (.*)")
ev = []
for l in lines:
    m = pat.match(l)
    if not m: continue
    ts = int(m.group(1)) + int(m.group(2)) / 1000.0
    ev.append((ts, int(m.group(3)), int(m.group(4)), m.group(5)))
print("parsed", len(ev), "events")
print("last ts:", ev[-1][0] if ev else None)
late = [e for e in ev if e[0] >= 24.0]
print("events >=24s:", len(late))
# summarize kinds
kinds = collections.Counter()
for ts, pid, tid, txt in late:
    kind = txt.split()[0] if txt.split() else "?"
    kinds[kind] += 1
print("kinds:", dict(kinds))
# non-TICK events from 24s
print("=== non-TICK events >=24s (first 120) ===")
n = 0
for ts, pid, tid, txt in late:
    if txt.startswith("TICK"):
        continue
    print(f"{ts:8.2f} p{pid} t{tid} {txt[:180]}")
    n += 1
    if n >= 120:
        break
# last 25 events overall
print("=== last 25 events ===")
for ts, pid, tid, txt in ev[-25:]:
    print(f"{ts:8.2f} p{pid} t{tid} {txt[:200]}")
