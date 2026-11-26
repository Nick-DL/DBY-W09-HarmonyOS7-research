#!/usr/bin/env python3
"""Analyze ds16 (no-reset) run: init progress, services, ioctls, last state."""
import pathlib, re
OUT = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds16")

print("=== h7hook.log ioctl requests ===")
raw = (OUT / "h7hook.log").read_bytes().decode("latin1", "replace")
reqs = re.findall(r"IOCTL[^\n]*", raw)
print("ioctl log lines:", len(reqs))
for r in reqs[:30]:
    print("  ", r[:160])
import collections
c = collections.Counter()
for r in reqs:
    m = re.search(r"IOCTL fd 0x([0-9a-f]+) 0x([0-9a-f]+)", r)
    if m:
        c[(m.group(1), m.group(2))] += 1
print("unique (fd,req):", len(c))
for (fd, req), n in c.most_common(30):
    print(f"  fd={fd} req={req} x{n}")

print()
print("=== kmsg tail ===")
b = (OUT / "h7-kmsg-ds.txt").read_bytes().replace(b"\x00", b"\n").decode("latin1", "replace")
lines = [l for l in b.splitlines() if l.strip()]
print("lines", len(lines))
for l in lines[-25:]:
    print(l[:220])
print("reboot/panic mentions:")
for l in lines:
    if re.search(r"(reboot:|Restarting|panic|watchdog|bootfail)", l, re.I):
        print("  ", l[:200])

print()
print("=== snapshot mounts growth ===")
s = (OUT / "h7-snap-ds.txt").read_bytes().replace(b"\x00", b"\n").decode("latin1", "replace")
blocks = s.split("=== MOUNTS ===")
print("snapshots:", len(blocks) - 1)
for i, blk in enumerate(blocks[1:]):
    nm = len([l for l in blk.splitlines() if l.startswith("/")])
    comm = re.search(r"=== PID1 COMM ===\s*\n?\s*(\S*)", blk)
    if i < 5 or i > len(blocks) - 6:
        print(f"  snap{i}: mounts~{nm} comm={comm.group(1) if comm else '?'}")

print()
print("=== hilog: service names seen ===")
h = (OUT / "hilog.txt").read_bytes().replace(b"\x00", b"\n").decode("latin1", "replace")
names = re.findall(r"\[([A-Za-z][A-Za-z0-9_]+)\]", h)
c2 = collections.Counter(names)
for n, k in c2.most_common(30):
    print(f"  {n}: {k}")
