#!/usr/bin/env python3
"""ds3 detailed analysis: stage markers, bootfail timers, panic, progress."""
import pathlib, re
OUT = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds3")

km = (OUT / "h7-kmsg-ds.txt").read_bytes().replace(b"\x00", b"\n").decode("utf-8", "replace")
lines = [l for l in km.splitlines() if l.strip()]
print("kmsg lines:", len(lines))
print("H7MLOG raw count:", km.count("H7MLOG"))
idx = [i for i, l in enumerate(lines) if "H7MLOG" in l]
print("H7MLOG line idxs:", idx[:5], "...", idx[-5:] if idx else "")
for i in idx:
    s = lines[i]
    j = s.find("H7MLOG")
    print("  ", s[j:j+200])

pat = re.compile(r"(bootfail|StartTimer|panic|Panic|watchdog|WATCHDOG|ExecReboot|startup_failed|reboot)", re.I)
hits = [(i, l) for i, l in enumerate(lines) if pat.search(l)]
print("\n=== bootfail/panic hits (last 60) ===")
for i, l in hits[-60:]:
    print(f"{i}: {l[:230]}")

print("\n=== tail 30 ===")
for l in lines[-30:]:
    print(l[:230])

print("\n=== hilog.txt content analysis ===")
h = (OUT / "hilog.txt").read_bytes().replace(b"\x00", b"\n").decode("utf-8", "replace")
hl = [l for l in h.splitlines() if l.strip()]
print("hilog lines:", len(hl))
for l in hl[:80]:
    print("  ", l[:260])
print("  ... tail:")
for l in hl[-40:]:
    print("  ", l[:260])
